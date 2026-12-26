// Patches the files that `flutter create` generated. Safe to run repeatedly.
// Run from the project root: dart run tool/configure_platforms.dart
import 'dart:io';

var failures = 0;

void patch(
  String path,
  String Function(String) edit, {
  required String expect,
}) {
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('MISSING  $path');
    failures++;
    return;
  }
  final before = file.readAsStringSync();
  final after = edit(before);
  if (!after.contains(expect)) {
    stderr.writeln('FAILED   $path (template changed; add "$expect" by hand)');
    failures++;
    return;
  }
  if (after != before) file.writeAsStringSync(after);
  stdout.writeln('${after == before ? 'ok      ' : 'patched '} $path');
}

/// Inserts [text] before the first match of [anchor] unless [marker] exists.
String insertBefore(String source, Pattern anchor, String text, String marker) {
  if (source.contains(marker)) return source;
  final match = anchor.allMatches(source).firstOrNull;
  if (match == null) return source;
  return source.replaceRange(match.start, match.start, text);
}

const permissions = [
  'INTERNET',
  'RECORD_AUDIO',
  'CAMERA',
  'POST_NOTIFICATIONS',
  'SCHEDULE_EXACT_ALARM',
  'RECEIVE_BOOT_COMPLETED',
  'USE_BIOMETRIC',
];

const receivers = '''
        <receiver android:exported="false"
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false"
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
''';

const plistKeys = {
  'NSMicrophoneUsageDescription':
      'Record your voice notes. Audio stays on this phone.',
  'NSCameraUsageDescription': 'Scan bills and documents.',
  'NSPhotoLibraryUsageDescription': 'Import photos of bills and documents.',
  'NSFaceIDUsageDescription': 'Unlock your private data.',
};

void main() {
  patch('android/app/src/main/AndroidManifest.xml', (s) {
    for (final name in permissions) {
      final full = 'android.permission.$name';
      s = insertBefore(
        s,
        RegExp(r'[ \t]*<application'),
        '    <uses-permission android:name="$full"/>\n',
        '"$full"',
      );
    }
    s = insertBefore(
      s,
      RegExp(r'[ \t]*</application>'),
      receivers,
      'ScheduledNotificationBootReceiver',
    );
    // Keys live in the Keystore, so a restored copy of the DB is unreadable.
    if (!s.contains('android:allowBackup')) {
      s = s.replaceFirst(
        '<application',
        '<application\n        android:allowBackup="false"',
      );
    }
    return s;
  }, expect: 'ScheduledNotificationBootReceiver');

  patch('android/app/build.gradle.kts', (s) {
    s = insertBefore(
      s,
      RegExp(r'[ \t]*sourceCompatibility'),
      '        isCoreLibraryDesugaringEnabled = true\n',
      'isCoreLibraryDesugaringEnabled',
    );
    if (!s.contains('proguard-rules.pro')) {
      s = s.replaceFirst(
        RegExp(r'release \{'),
        'release {\n            proguardFiles(\n'
        '                getDefaultProguardFile("proguard-android-optimize.txt"),\n'
        '                "proguard-rules.pro")',
      );
    }
    if (!s.contains('desugar_jdk_libs')) {
      s +=
          '\ndependencies {\n'
          '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
          '    // Hindi (Devanagari) OCR model for ML Kit.\n'
          '    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")\n'
          '}\n';
    }
    return s;
  }, expect: 'isCoreLibraryDesugaringEnabled');

  final rules = File('android/app/proguard-rules.pro');
  if (Directory('android/app').existsSync() && !rules.existsSync()) {
    rules.writeAsStringSync(
      '# ML Kit script models that are not bundled in this app.\n'
      '-dontwarn com.google.mlkit.vision.text.chinese.**\n'
      '-dontwarn com.google.mlkit.vision.text.japanese.**\n'
      '-dontwarn com.google.mlkit.vision.text.korean.**\n',
    );
  }

  // local_auth needs a FragmentActivity.
  final activity = Directory('android/app/src/main')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('MainActivity.kt'))
      .firstOrNull;
  patch(
    activity?.path ?? 'MainActivity.kt',
    (s) =>
        s.replaceAll(RegExp(r'\bFlutterActivity\b'), 'FlutterFragmentActivity'),
    expect: 'FlutterFragmentActivity',
  );

  patch('ios/Runner/Info.plist', (s) {
    for (final entry in plistKeys.entries) {
      if (s.contains('<key>${entry.key}</key>')) continue;
      final end = s.lastIndexOf('</dict>');
      s = s.replaceRange(
        end,
        end,
        '\t<key>${entry.key}</key>\n\t<string>${entry.value}</string>\n',
      );
    }
    return s;
  }, expect: 'NSFaceIDUsageDescription');

  patch('ios/Runner/AppDelegate.swift', (s) {
    if (s.contains('UNUserNotificationCenter')) return s;
    s = s.replaceFirst(
      'import UIKit',
      'import UIKit\nimport UserNotifications',
    );
    return insertBefore(
      s,
      RegExp(r'[ \t]*return super\.application'),
      '    UNUserNotificationCenter.current().delegate = self\n',
      'current().delegate',
    );
  }, expect: 'UNUserNotificationCenter.current().delegate = self');

  if (failures > 0) exitCode = 1;
}
