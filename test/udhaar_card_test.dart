import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:personal_life_manager/features/ledger_khata/udhaar_card/udhaar_card_controller.dart';
import 'package:personal_life_manager/features/ledger_khata/udhaar_card/udhaar_card_exporter.dart';
import 'package:personal_life_manager/features/ledger_khata/udhaar_card/udhaar_card_models.dart';
import 'package:personal_life_manager/features/ledger_khata/udhaar_card/udhaar_card_widget.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  final samplePng = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1, 2]);

  group('UdhaarCardData', () {
    test('formats amounts, currencies, captions, and deterministic hash', () {
      final data = UdhaarCardData(
        borrowerName: '  Ramesh Ji  ',
        amountPaise: 12345650,
        currency: '₹',
        dueDate: DateTime(2027, 1, 5),
        note: '  Doodh ka hisab  ',
        preset: UdhaarCardPreset.overdue,
      );

      expect(data.displayName, 'Ramesh Ji');
      expect(data.formattedAmount, '₹1,23,456.50');
      expect(data.formattedDueDate, '05 Jan 2027');
      expect(data.displayNote, 'Doodh ka hisab');
      expect(data.shareCaption, contains('PAYMENT OVERDUE'));
      expect(data.shareCaption, contains(kUdhaarCardFooter));

      final npr = data.copyWith(currency: 'NPR');
      expect(npr.formattedAmount, 'NPR 1,23,456.50');

      final same = UdhaarCardData(
        borrowerName: 'Ramesh Ji',
        amountPaise: 12345650,
        currency: '₹',
        dueDate: DateTime(2027, 1, 5),
        note: 'Doodh ka hisab',
        preset: UdhaarCardPreset.overdue,
      );
      expect(data.cacheKey, same.cacheKey);
      expect(data.cacheKey, isNot(equals(npr.cacheKey)));
      expect(data, equals(same));
      expect(data.hashCode, equals(same.hashCode));
    });

    test('handles empty name and missing due date/note cleanly', () {
      const data = UdhaarCardData(borrowerName: '   ', amountPaise: 0);
      expect(data.displayName, '—');
      expect(data.formattedAmount, '₹0.00');
      expect(data.formattedDueDate, 'Not specified');
      expect(data.displayNote, isNull);
    });
  });

  group('UdhaarCardExporter', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('plm_udhaar_test_');
    });

    tearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    test('writes deterministic hashed PNG, prunes stale files, and shares', () async {
      final exportDir = Directory(p.join(tmpDir.path, 'udhaar_cards'));
      await exportDir.create(recursive: true);
      final stale = File(p.join(exportDir.path, 'plm_udhaar_old.png'));
      await stale.writeAsBytes([1, 2, 3]);
      await stale.setLastModified(
        DateTime.now().subtract(const Duration(hours: 3)),
      );
      final leftoverPart = File(
        p.join(exportDir.path, 'plm_udhaar_broken.png.part'),
      );
      await leftoverPart.writeAsBytes([4, 5, 6]);

      XFile? sharedFile;
      String? sharedText;
      double? usedRatio;

      final exporter = UdhaarCardExporter(
        maxPixelRatio: 2.5,
        tempDirProvider: () async => tmpDir,
        encoder: (key, {required pixelRatio}) async {
          usedRatio = pixelRatio;
          return samplePng;
        },
        sharer: (file, {text, subject, title}) async {
          sharedFile = file;
          sharedText = text;
        },
      );

      final data = UdhaarCardData(
        borrowerName: 'Sagar',
        amountPaise: 50000,
        preset: UdhaarCardPreset.politeReminder,
      );
      final file = await exporter.exportAndShare(
        boundaryKey: GlobalKey(),
        data: data,
        pixelRatio: 3.0, // Capped to maxPixelRatio: 2.5
      );

      expect(usedRatio, 2.5);
      expect(file.path, endsWith('plm_udhaar_${data.cacheKey}.png'));
      expect(await file.readAsBytes(), samplePng);
      expect(await stale.exists(), isFalse);
      expect(await leftoverPart.exists(), isFalse);
      expect(sharedFile?.path, file.path);
      expect(sharedFile?.mimeType, 'image/png');
      expect(sharedText, contains(kUdhaarCardFooter));
    });

    test('throws typed errors for disposed, empty PNG, and share failure', () async {
      const data = UdhaarCardData(borrowerName: 'Amit', amountPaise: 10000);

      final disposedExporter = UdhaarCardExporter(
        tempDirProvider: () async => tmpDir,
        encoder: (key, {required pixelRatio}) async => samplePng,
        sharer: (file, {text, subject, title}) async {},
      );
      await expectLater(
        () => disposedExporter.exportAndShare(
          boundaryKey: GlobalKey(),
          data: data,
          isMounted: () => false,
        ),
        throwsA(
          isA<UdhaarCardExportException>().having(
            (e) => e.error,
            'error',
            UdhaarCardExportError.disposed,
          ),
        ),
      );

      final emptyExporter = UdhaarCardExporter(
        tempDirProvider: () async => tmpDir,
        encoder: (key, {required pixelRatio}) async => Uint8List(0),
        sharer: (file, {text, subject, title}) async {},
      );
      await expectLater(
        () => emptyExporter.exportAndShare(
          boundaryKey: GlobalKey(),
          data: data,
        ),
        throwsA(
          isA<UdhaarCardExportException>().having(
            (e) => e.error,
            'error',
            UdhaarCardExportError.encodeFailed,
          ),
        ),
      );

      final failShareExporter = UdhaarCardExporter(
        tempDirProvider: () async => tmpDir,
        encoder: (key, {required pixelRatio}) async => samplePng,
        sharer: (file, {text, subject, title}) async {
          throw Exception('share cancelled or crashed');
        },
      );
      await expectLater(
        () => failShareExporter.exportAndShare(
          boundaryKey: GlobalKey(),
          data: data,
        ),
        throwsA(
          isA<UdhaarCardExportException>().having(
            (e) => e.error,
            'error',
            UdhaarCardExportError.shareFailed,
          ),
        ),
      );
    });
  });

  group('UdhaarCardController', () {
    test('blocks concurrent double-tap exports and updates state live', () async {
      final tmpDir = await Directory.systemTemp.createTemp('plm_udhaar_ctrl_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final shareCompleter = Completer<void>();
      var encodeCalls = 0;

      final container = ProviderContainer(
        overrides: [
          udhaarCardExporterProvider.overrideWithValue(
            UdhaarCardExporter(
              tempDirProvider: () async => tmpDir,
              encoder: (key, {required pixelRatio}) async {
                encodeCalls++;
                return samplePng;
              },
              sharer: (file, {text, subject, title}) => shareCompleter.future,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      const initial = UdhaarCardData(
        borrowerName: 'Ramesh',
        amountPaise: 50000,
      );
      final provider = udhaarCardControllerProvider(initial);
      // Keep the autoDispose provider alive while the test simulates a screen.
      final sub = container.listen(provider, (_, _) {});
      addTearDown(sub.close);
      final notifier = container.read(provider.notifier);

      notifier.setBorrowerName('Bikas');
      notifier.setAmountText('1,250.75');
      notifier.setPreset(UdhaarCardPreset.settledReceipt);

      final updated = container.read(provider).data;
      expect(updated.borrowerName, 'Bikas');
      expect(updated.amountPaise, 125075);
      expect(updated.preset, UdhaarCardPreset.settledReceipt);

      final first = notifier.exportAndShare(
        boundaryKey: GlobalKey(),
        isMounted: () => true,
      );
      final second = await notifier.exportAndShare(
        boundaryKey: GlobalKey(),
        isMounted: () => true,
      );
      expect(second, isFalse);
      expect(container.read(provider).isExporting, isTrue);

      shareCompleter.complete();
      expect(await first, isTrue);
      expect(container.read(provider).isExporting, isFalse);
      expect(container.read(provider).lastSharedPath, isNotNull);
      expect(encodeCalls, 1);
    });
  });

  group('UdhaarCardWidget', () {
    testWidgets('renders all presets and extreme inputs without overflow', (
      tester,
    ) async {
      final boundaryKey = GlobalKey();
      for (final preset in UdhaarCardPreset.values) {
        final extreme = UdhaarCardData(
          borrowerName:
              'रामप्रसाद बहादुर खतिवडा — Very Long Business Contact Name '
              '${'Extra ' * 18}',
          amountPaise: 99999999999,
          currency: 'NPR',
          dueDate: DateTime(2027, 12, 31),
          note:
              'दूध, राशन, बिजुली बिल और उधार का पूरा हिसाब किताब '
              '${'long ledger note ' * 20}',
          preset: preset,
          locale: const Locale('hi', 'IN'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: UdhaarCardCaptureFrame(
                  boundaryKey: boundaryKey,
                  data: extreme,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text(preset.theme.badgeLabel), findsOneWidget);
        expect(find.text(kUdhaarCardFooter), findsOneWidget);
        expect(
          tester.getSize(find.byKey(boundaryKey)),
          const Size(kUdhaarCardLogicalWidth, kUdhaarCardLogicalHeight),
        );
      }
    });
  });
}
