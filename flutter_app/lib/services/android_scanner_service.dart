import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/scan_models.dart';

class AndroidScannerService {
  static const MethodChannel _channel =
      MethodChannel('com.permishield.permishield/scanner');
  static const EventChannel _events =
      EventChannel('com.permishield.permishield/install_events');

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Stream<String> get installEvents {
    if (!isAndroid) return const Stream.empty();
    return _events.receiveBroadcastStream().map((e) => e.toString());
  }

  Future<DeviceInfo> getDeviceInfo() async {
    if (!isAndroid) {
      return const DeviceInfo(
        brand: 'Non-Android',
        model: 'Host',
        androidVersion: '-',
        sdkInt: 0,
      );
    }
    final res = await _channel.invokeMethod<Map>('getDeviceInfo');
    return DeviceInfo.fromMap(res);
  }

  /// Queries real user-installed apps from Android PackageManager (no system apps).
  Future<List<Map<String, dynamic>>> getInstalledApps() async {
    if (!isAndroid) return [];
    final list = await _channel.invokeMethod<List>(
      'getInstalledApps',
      {'includeSystem': false},
    );
    if (list == null) return [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>?> getAppByPackage(String packageName) async {
    if (!isAndroid) return null;
    final res = await _channel.invokeMethod<Map>(
      'getAppByPackage',
      {'packageName': packageName},
    );
    return res == null ? null : Map<String, dynamic>.from(res);
  }

  Future<String?> consumePendingScannedPackage() async {
    if (!isAndroid) return null;
    return await _channel.invokeMethod<String>('consumePendingScannedPackage');
  }

  Future<GuardStatus> getAutoScanStatus() async {
    if (!isAndroid) return const GuardStatus();
    final map = await _channel.invokeMethod<Map>('getAutoScanStatus');
    return GuardStatus.fromMap(map);
  }

  Future<GuardStatus> setAutoScanConsentAndEnabled({
    required bool consentGranted,
    required bool enabled,
  }) async {
    if (!isAndroid) return const GuardStatus();
    final map = await _channel.invokeMethod<Map>(
      'setAutoScanConsentAndEnabled',
      {'consentGranted': consentGranted, 'enabled': enabled},
    );
    return GuardStatus.fromMap(map);
  }

  Future<void> requestOverlayPermission() async {
    if (isAndroid) {
      await _channel.invokeMethod('requestOverlayPermission');
    }
  }

  Future<void> requestNotificationPermission() async {
    if (isAndroid) {
      await _channel.invokeMethod('requestNotificationPermission');
    }
  }

  Future<void> openAppSettings(String packageName) async {
    if (isAndroid) {
      await _channel.invokeMethod('openAppSettings', {'packageName': packageName});
    }
  }
}
