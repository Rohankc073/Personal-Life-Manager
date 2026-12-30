import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'udhaar_card_models.dart';

/// Seam for encoding a [RepaintBoundary] into PNG bytes (injectable in tests).
typedef UdhaarPngEncoder =
    Future<Uint8List> Function(
      GlobalKey boundaryKey, {
      required double pixelRatio,
    });

/// Seam for resolving the temporary directory (injectable in tests).
typedef UdhaarTempDirProvider = Future<Directory> Function();

/// Seam for awaiting the next painted frame (injectable in tests).
typedef UdhaarFrameWaiter = Future<void> Function();

/// Seam for invoking the OS share sheet with the exported file.
typedef UdhaarFileSharer =
    Future<void> Function(
      XFile file, {
      String? text,
      String? subject,
      String? title,
    });

/// Deterministic, OOM-safe PNG exporter and one-tap share pipeline for
/// [UdhaarCardWidget].
class UdhaarCardExporter {
  UdhaarCardExporter({
    UdhaarPngEncoder? encoder,
    UdhaarTempDirProvider? tempDirProvider,
    UdhaarFileSharer? sharer,
    UdhaarFrameWaiter? frameWaiter,
    this.maxPixelRatio = kUdhaarCardMaxPixelRatio,
    this.staleAge = const Duration(hours: 1),
  }) : _encoder = encoder ?? defaultEncodeBoundaryToPng,
       _tempDirProvider = tempDirProvider ?? getTemporaryDirectory,
       _sharer = sharer ?? defaultShareFile,
       _frameWaiter = frameWaiter ?? defaultWaitForFrame;

  final UdhaarPngEncoder _encoder;
  final UdhaarTempDirProvider _tempDirProvider;
  final UdhaarFileSharer _sharer;
  final UdhaarFrameWaiter _frameWaiter;

  /// Upper cap on `pixelRatio` to prevent OOM on low-RAM devices.
  final double maxPixelRatio;

  /// Files older than this in `temp/udhaar_cards/` are pruned on each export.
  /// Recent files stay intact so asynchronous Android/WhatsApp receivers can
  /// finish reading the URI after `share()` returns.
  final Duration staleAge;

  static const _subDir = 'udhaar_cards';

  /// Captures [boundaryKey] to PNG bytes, writes them atomically to a
  /// deterministic hashed temp file, and invokes the share sheet.
  Future<File> exportAndShare({
    required GlobalKey boundaryKey,
    required UdhaarCardData data,
    double pixelRatio = kUdhaarCardDefaultPixelRatio,
    bool Function()? isMounted,
  }) async {
    if (isMounted != null && !isMounted()) {
      throw const UdhaarCardExportException(
        UdhaarCardExportError.disposed,
        'Screen was closed before exporting the card.',
      );
    }

    final safeRatio = pixelRatio.clamp(1.0, maxPixelRatio);

    // Ensure the boundary exists and has finished painting before capture.
    final renderObject = boundaryKey.currentContext?.findRenderObject();
    if (renderObject is RenderRepaintBoundary) {
      var attempts = 0;
      while (renderObject.debugNeedsPaint && attempts < 2) {
        await _frameWaiter();
        attempts++;
        if (isMounted != null && !isMounted()) {
          throw const UdhaarCardExportException(
            UdhaarCardExportError.disposed,
            'Screen was closed while waiting to paint the card.',
          );
        }
      }
      if (renderObject.debugNeedsPaint) {
        throw const UdhaarCardExportException(
          UdhaarCardExportError.notPainted,
          'Card has not finished painting yet. Please try again.',
        );
      }
    } else if (_encoder == defaultEncodeBoundaryToPng) {
      throw const UdhaarCardExportException(
        UdhaarCardExportError.boundaryMissing,
        'Card preview is not ready to capture.',
      );
    }

    final Uint8List pngBytes;
    try {
      pngBytes = await _encoder(boundaryKey, pixelRatio: safeRatio);
    } on UdhaarCardExportException {
      rethrow;
    } catch (error) {
      throw UdhaarCardExportException(
        UdhaarCardExportError.encodeFailed,
        'Failed to encode the Udhaar card as PNG.',
        cause: error,
      );
    }
    if (pngBytes.isEmpty) {
      throw const UdhaarCardExportException(
        UdhaarCardExportError.encodeFailed,
        'Encoded PNG output was empty.',
      );
    }

    File? partFile;
    final File targetFile;
    try {
      final root = await _tempDirProvider();
      final exportDir = Directory(p.join(root.path, _subDir));
      await exportDir.create(recursive: true);
      await _pruneStaleFiles(exportDir);

      targetFile = File(p.join(exportDir.path, 'plm_udhaar_${data.cacheKey}.png'));
      partFile = File('${targetFile.path}.part');
      await partFile.writeAsBytes(pngBytes, flush: true);
      await partFile.rename(targetFile.path);
      partFile = null;
    } catch (error) {
      throw UdhaarCardExportException(
        UdhaarCardExportError.ioFailed,
        'Could not write the Udhaar card image to temporary storage.',
        cause: error,
      );
    } finally {
      if (partFile != null) {
        try {
          if (await partFile.exists()) await partFile.delete();
        } catch (_) {
          // Best-effort cleanup of incomplete temp writes.
        }
      }
    }

    if (isMounted != null && !isMounted()) {
      throw const UdhaarCardExportException(
        UdhaarCardExportError.disposed,
        'Screen was closed before opening the share sheet.',
      );
    }

    try {
      final xFile = XFile(
        targetFile.path,
        mimeType: 'image/png',
        name: p.basename(targetFile.path),
      );
      await _sharer(
        xFile,
        text: data.shareCaption,
        subject: data.preset.theme.badgeLabel,
        title: 'Share Udhaar Card',
      );
    } catch (error) {
      throw UdhaarCardExportException(
        UdhaarCardExportError.shareFailed,
        'Could not open the share sheet.',
        cause: error,
      );
    }

    return targetFile;
  }

  Future<void> _pruneStaleFiles(Directory exportDir) async {
    final cutoff = DateTime.now().subtract(staleAge);
    try {
      await for (final entity in exportDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith('plm_udhaar_')) continue;
        final isPart = name.endsWith('.part');
        if (isPart) {
          await entity.delete();
          continue;
        }
        final stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Non-fatal: never block sharing if pruning fails.
    }
  }

  static Future<void> defaultWaitForFrame() =>
      SchedulerBinding.instance.endOfFrame;

  static Future<Uint8List> defaultEncodeBoundaryToPng(
    GlobalKey boundaryKey, {
    required double pixelRatio,
  }) async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw const UdhaarCardExportException(
        UdhaarCardExportError.boundaryMissing,
        'Card preview is not ready to capture.',
      );
    }
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw const UdhaarCardExportException(
          UdhaarCardExportError.encodeFailed,
          'Could not convert rendered image to PNG bytes.',
        );
      }
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  static Future<void> defaultShareFile(
    XFile file, {
    String? text,
    String? subject,
    String? title,
  }) async {
    await SharePlus.instance.share(
      ShareParams(files: [file], text: text, subject: subject, title: title),
    );
  }
}

final udhaarCardExporterProvider = Provider<UdhaarCardExporter>(
  (ref) => UdhaarCardExporter(),
);
