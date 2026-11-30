import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

enum RiskLevel { safe, suspicious, malicious }

enum PermissionSeverity { low, medium, high }

extension RiskLevelUi on RiskLevel {
  String get label {
    switch (this) {
      case RiskLevel.safe:
        return 'SAFE';
      case RiskLevel.suspicious:
        return 'SUSPICIOUS';
      case RiskLevel.malicious:
        return 'MALICIOUS';
    }
  }

  String get shortTag {
    switch (this) {
      case RiskLevel.safe:
        return 'RISK';
      case RiskLevel.suspicious:
        return 'RISK';
      case RiskLevel.malicious:
        return 'RISK';
    }
  }

  Color get color {
    switch (this) {
      case RiskLevel.safe:
        return AppColors.safeGreen;
      case RiskLevel.suspicious:
        return AppColors.warnAmber;
      case RiskLevel.malicious:
        return AppColors.dangerRed;
    }
  }

  IconData get icon {
    switch (this) {
      case RiskLevel.safe:
        return Icons.verified_user_rounded;
      case RiskLevel.suspicious:
        return Icons.warning_amber_rounded;
      case RiskLevel.malicious:
        return Icons.gpp_bad_rounded;
    }
  }
}

class PermissionDetail {
  final String fullName;
  final String shortName;
  final String title;
  final String category;
  final PermissionSeverity severity;
  final String whyMalicious;

  const PermissionDetail({
    required this.fullName,
    required this.shortName,
    required this.title,
    required this.category,
    required this.severity,
    required this.whyMalicious,
  });

  Color get color {
    switch (severity) {
      case PermissionSeverity.low:
        return AppColors.safeGreen;
      case PermissionSeverity.medium:
        return AppColors.warnAmber;
      case PermissionSeverity.high:
        return AppColors.dangerRed;
    }
  }

  String get severityLabel {
    switch (severity) {
      case PermissionSeverity.low:
        return 'Normal';
      case PermissionSeverity.medium:
        return 'Elevated';
      case PermissionSeverity.high:
        return 'Dangerous';
    }
  }
}

class ScannedApp {
  final String appName;
  final String packageName;
  final String versionName;
  final bool isSystemApp;
  final int installedTime;
  final Uint8List? iconBytes;
  final List<String> rawPermissions;
  final List<PermissionDetail> permissionDetails;
  final double malwareProbability;
  final RiskLevel riskLevel;
  final List<String> mlReasons;
  final int dangerousCount;

  const ScannedApp({
    required this.appName,
    required this.packageName,
    required this.versionName,
    required this.isSystemApp,
    required this.installedTime,
    required this.iconBytes,
    required this.rawPermissions,
    required this.permissionDetails,
    required this.malwareProbability,
    required this.riskLevel,
    required this.mlReasons,
    required this.dangerousCount,
  });

  int get riskPercent => (malwareProbability * 100).round().clamp(0, 100);
}

class GuardStatus {
  final bool consentGranted;
  final bool enabled;
  final bool canDrawOverlays;
  final bool hasNotificationPermission;

  const GuardStatus({
    this.consentGranted = false,
    this.enabled = false,
    this.canDrawOverlays = false,
    this.hasNotificationPermission = false,
  });

  factory GuardStatus.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const GuardStatus();
    return GuardStatus(
      consentGranted: map['consentGranted'] == true,
      enabled: map['enabled'] == true,
      canDrawOverlays: map['canDrawOverlays'] == true,
      hasNotificationPermission: map['hasNotificationPermission'] == true,
    );
  }
}

class DeviceInfo {
  final String brand;
  final String model;
  final String androidVersion;
  final int sdkInt;

  const DeviceInfo({
    this.brand = 'Android',
    this.model = 'Device',
    this.androidVersion = '14',
    this.sdkInt = 34,
  });

  factory DeviceInfo.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const DeviceInfo();
    return DeviceInfo(
      brand: (map['brand'] ?? 'Android').toString(),
      model: (map['model'] ?? 'Device').toString(),
      androidVersion: (map['androidVersion'] ?? '14').toString(),
      sdkInt: (map['sdkInt'] is int) ? map['sdkInt'] as int : 34,
    );
  }
}
