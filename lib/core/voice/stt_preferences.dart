import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Output script for offline speech-to-text transcripts.
enum SttOutputScript {
  /// Hindi in Devanagari + English in Latin (AksharSTT native output).
  mixed,

  /// Everything in Roman/Latin script (Hinglish).
  roman,
}

extension SttOutputScriptLabel on SttOutputScript {
  String get label => switch (this) {
    SttOutputScript.mixed => 'Mixed (हिंदी + English)',
    SttOutputScript.roman => 'Roman (Hinglish)',
  };

  String get shortLabel => switch (this) {
    SttOutputScript.mixed => 'Mixed',
    SttOutputScript.roman => 'Roman',
  };

  String get example => switch (this) {
    SttOutputScript.mixed => 'कल सुबह आठ बजे meeting है',
    SttOutputScript.roman => 'kal subah aath baje meeting hai',
  };
}

class SttSettings {
  const SttSettings({
    this.outputScript = SttOutputScript.roman,
    this.hasChosenScript = false,
  });

  final SttOutputScript outputScript;
  final bool hasChosenScript;

  SttSettings copyWith({SttOutputScript? outputScript, bool? hasChosenScript}) {
    return SttSettings(
      outputScript: outputScript ?? this.outputScript,
      hasChosenScript: hasChosenScript ?? this.hasChosenScript,
    );
  }
}

/// Persists STT preferences locally in app support storage.
class SttPreferencesStore {
  const SttPreferencesStore({this.fileOverride});

  final File? fileOverride;

  Future<File> _file() async {
    final override = fileOverride;
    if (override != null) return override;
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'stt_settings.json'));
  }

  Future<SttSettings> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const SttSettings();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return const SttSettings();
      final rawScript = decoded['output_script'];
      final script = rawScript == 'mixed'
          ? SttOutputScript.mixed
          : SttOutputScript.roman;
      final chosen = decoded['has_chosen_script'] == true;
      return SttSettings(outputScript: script, hasChosenScript: chosen);
    } catch (_) {
      return const SttSettings();
    }
  }

  Future<void> save(SttSettings settings) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'output_script': settings.outputScript.name,
        'has_chosen_script': settings.hasChosenScript,
      }),
    );
  }
}

class SttPreferencesNotifier extends AsyncNotifier<SttSettings> {
  @override
  Future<SttSettings> build() => ref.watch(sttPreferencesStoreProvider).load();

  Future<void> setOutputScript(SttOutputScript script) async {
    final next = SttSettings(outputScript: script, hasChosenScript: true);
    state = AsyncData(next);
    await ref.read(sttPreferencesStoreProvider).save(next);
  }
}

final sttPreferencesStoreProvider = Provider<SttPreferencesStore>(
  (ref) => const SttPreferencesStore(),
);

final sttPreferencesProvider =
    AsyncNotifierProvider<SttPreferencesNotifier, SttSettings>(
      SttPreferencesNotifier.new,
    );
