import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

import 'model_config.dart';

/// Minimal device facts needed to choose an offline model.
class DeviceProfile {
  const DeviceProfile({
    required this.osName,
    required this.osVersion,
    required this.ramBytes,
    this.sdkInt,
    this.isArm64 = false,
  });

  /// `android`, `ios` or `unsupported`.
  final String osName;

  /// Android release number or iOS version, such as `16.4`.
  final String osVersion;

  final int ramBytes;

  /// Android API level. Null on iOS.
  final int? sdkInt;

  final bool isArm64;

  bool get supportsOfflineModel {
    if (osName == 'ios') {
      final version = parseOsVersion(osVersion);
      if (version == null) return false;
      if (version.major != 16) return version.major > 16;
      return version.minor >= 4;
    }
    if (osName == 'android') {
      // Flutter's minimum is Android 7.0 (API 24), and llamadart ships
      // native runtimes for Android arm64 only.
      return (sdkInt ?? 0) >= 24 && isArm64;
    }
    return false;
  }
}

/// Reads the first `major.minor` version number from a platform string.
({int major, int minor})? parseOsVersion(String raw) {
  final match = RegExp(r'(\d+)(?:\.(\d+))?').firstMatch(raw);
  if (match == null) return null;
  return (
    major: int.parse(match.group(1)!),
    minor: int.parse(match.group(2) ?? '0'),
  );
}

/// Best default model for this device, or null when this OS/ABI cannot run it.
///
/// The 4B model stays optional; install helpers can select it with an explicit
/// choice on a high-RAM device.
LocalModelConfig? preferredModelFor(DeviceProfile device) {
  if (!device.supportsOfflineModel) return null;
  if (device.ramBytes >= qwenFastModel.minRamBytes) return qwenFastModel;
  if (device.ramBytes >= qwenLiteModel.minRamBytes) return qwenLiteModel;
  return null;
}

/// Local model files this device may load, in preferred order.
List<LocalModelConfig> compatibleModelsFor(DeviceProfile device) {
  if (!device.supportsOfflineModel) return const [];
  return [
    if (device.ramBytes >= qwenFastModel.minRamBytes) qwenFastModel,
    if (device.ramBytes >= qwenLiteModel.minRamBytes) qwenLiteModel,
    if (device.ramBytes >= qwenHindi4BModel.minRamBytes) qwenHindi4BModel,
  ];
}

/// `device_info_plus` reports physical RAM in MB, not bytes.
const _bytesPerMb = 1024 * 1024;

/// Reads the actual Android/iOS version, RAM and ABI from the device.
Future<DeviceProfile> readDeviceProfile() async {
  final plugin = DeviceInfoPlugin();
  if (Platform.isAndroid) {
    final info = await plugin.androidInfo;
    return DeviceProfile(
      osName: 'android',
      osVersion: info.version.release,
      sdkInt: info.version.sdkInt,
      ramBytes: info.physicalRamSize * _bytesPerMb,
      isArm64: info.supportedAbis.contains('arm64-v8a'),
    );
  }
  if (Platform.isIOS) {
    final info = await plugin.iosInfo;
    return DeviceProfile(
      osName: 'ios',
      osVersion: info.systemVersion,
      ramBytes: info.physicalRamSize * _bytesPerMb,
      // All iOS devices supported by the app are arm64.
      isArm64: true,
    );
  }
  return const DeviceProfile(osName: 'unsupported', osVersion: '', ramBytes: 0);
}
