import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../data/permission_knowledge_base.dart';
import '../models/scan_models.dart';

class ModelBenchmark {
  final String name;
  final double cvRocAuc;
  final double testAccuracy;
  final double testPrecision;
  final double testRecall;
  final double testF1;
  final double testRocAuc;
  final double testPrAuc;
  final List<List<int>> confusionMatrix;

  const ModelBenchmark({
    required this.name,
    required this.cvRocAuc,
    required this.testAccuracy,
    required this.testPrecision,
    required this.testRecall,
    required this.testF1,
    required this.testRocAuc,
    required this.testPrAuc,
    required this.confusionMatrix,
  });

  factory ModelBenchmark.fromJson(Map<String, dynamic> j) {
    final cmRaw = (j['confusion_matrix'] as List<dynamic>)
        .map((r) => (r as List<dynamic>).map((v) => (v as num).toInt()).toList())
        .toList();
    return ModelBenchmark(
      name: j['name'] as String,
      cvRocAuc: (j['cv_roc_auc'] as num).toDouble(),
      testAccuracy: (j['test_accuracy'] as num).toDouble(),
      testPrecision: (j['test_precision'] as num).toDouble(),
      testRecall: (j['test_recall'] as num).toDouble(),
      testF1: (j['test_f1'] as num).toDouble(),
      testRocAuc: (j['test_roc_auc'] as num).toDouble(),
      testPrAuc: (j['test_pr_auc'] as num).toDouble(),
      confusionMatrix: cmRaw,
    );
  }
}

class TopFeatureInfo {
  final String feature;
  final double importance;

  const TopFeatureInfo({required this.feature, required this.importance});
}

class MlClassifier {
  bool _loaded = false;
  late String modelType;
  late String modelName;
  late double baseMargin;
  late List<String> featureNames;
  late List<String> permissionFeatures;
  late Map<String, int> permIndexMap;
  late List<dynamic> trees;

  late Set<String> dangerousGroup;
  late Set<String> smsCallGroup;
  late Set<String> spywareGroup;
  late Set<String> accountHijackGroup;
  late Set<String> systemTamperGroup;
  late Set<String> launcherAbuseGroup;

  List<ModelBenchmark> benchmarks = [];
  Map<String, dynamic> datasetStats = {};
  List<TopFeatureInfo> topFeatures = [];

  bool get isLoaded => _loaded;

  Future<void> loadModel() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/ml/permishield_model.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;

    modelType = data['model_type'] as String;
    modelName = data['model_name'] as String;
    baseMargin = ((data['base_margin'] ?? 0.0) as num).toDouble();
    featureNames = List<String>.from(data['feature_names'] as List);
    permissionFeatures = List<String>.from(data['permission_features'] as List);
    permIndexMap = {
      for (int i = 0; i < permissionFeatures.length; i++) permissionFeatures[i]: i,
    };
    trees = (data['trees'] as List<dynamic>?) ?? [];

    final groups = data['feature_groups'] as Map<String, dynamic>;
    dangerousGroup = Set<String>.from(groups['dangerous'] as List);
    smsCallGroup = Set<String>.from(groups['sms_call'] as List);
    spywareGroup = Set<String>.from(groups['spyware'] as List);
    accountHijackGroup = Set<String>.from(groups['account_hijack'] as List);
    systemTamperGroup = Set<String>.from(groups['system_tamper'] as List);
    launcherAbuseGroup = Set<String>.from(groups['launcher_abuse'] as List);

    benchmarks = (data['evaluation_summary'] as List<dynamic>)
        .map((e) => ModelBenchmark.fromJson(e as Map<String, dynamic>))
        .toList();
    datasetStats = Map<String, dynamic>.from(data['dataset_stats'] as Map);
    topFeatures = (data['top_features'] as List<dynamic>)
        .map((e) => TopFeatureInfo(
              feature: e['feature'] as String,
              importance: (e['importance'] as num).toDouble(),
            ))
        .toList();

    _loaded = true;
  }

  double predictProbability(List<String> requestedPermissions) {
    final permSet = requestedPermissions.toSet();
    final vec = Float64List(featureNames.length);

    double totalPerms = 0;
    double dangerousCnt = 0;
    double smsCallCnt = 0;
    double spywareCnt = 0;
    double accountCnt = 0;
    double systemCnt = 0;
    double launcherCnt = 0;

    for (final p in permissionFeatures) {
      if (permSet.contains(p)) {
        final idx = permIndexMap[p]!;
        vec[idx] = 1.0;
        totalPerms += 1.0;
        if (dangerousGroup.contains(p)) dangerousCnt += 1.0;
        if (smsCallGroup.contains(p)) smsCallCnt += 1.0;
        if (spywareGroup.contains(p)) spywareCnt += 1.0;
        if (accountHijackGroup.contains(p)) accountCnt += 1.0;
        if (systemTamperGroup.contains(p)) systemCnt += 1.0;
        if (launcherAbuseGroup.contains(p)) launcherCnt += 1.0;
      }
    }

    bool has(String p) => permIndexMap.containsKey(p) && permSet.contains(p);

    final hasInternet = has('android.permission.INTERNET') ? 1.0 : 0.0;
    final hasBoot = has('android.permission.RECEIVE_BOOT_COMPLETED') ? 1.0 : 0.0;
    final hasOverlay = has('android.permission.SYSTEM_ALERT_WINDOW') ? 1.0 : 0.0;
    final hasTasks = has('android.permission.GET_TASKS') ? 1.0 : 0.0;
    final hasReadPhone = has('android.permission.READ_PHONE_STATE') ? 1.0 : 0.0;
    final hasSms = (has('android.permission.SEND_SMS') ||
            has('android.permission.READ_SMS') ||
            has('android.permission.RECEIVE_SMS'))
        ? 1.0
        : 0.0;
    final hasCamMic = (has('android.permission.RECORD_AUDIO') ||
            has('android.permission.CAMERA'))
        ? 1.0
        : 0.0;
    final hasLoc = (has('android.permission.ACCESS_FINE_LOCATION') ||
            has('android.permission.ACCESS_COARSE_LOCATION'))
        ? 1.0
        : 0.0;

    final offset = permissionFeatures.length;
    vec[offset + 0] = totalPerms;
    vec[offset + 1] = dangerousCnt;
    vec[offset + 2] = totalPerms > 0 ? (dangerousCnt / totalPerms) : 0.0;
    vec[offset + 3] = smsCallCnt;
    vec[offset + 4] = spywareCnt;
    vec[offset + 5] = accountCnt;
    vec[offset + 6] = systemCnt;
    vec[offset + 7] = launcherCnt;
    vec[offset + 8] = hasSms * hasInternet;
    vec[offset + 9] = hasCamMic * hasLoc * hasInternet;
    vec[offset + 10] = hasBoot * ((hasOverlay + hasTasks) > 0 ? 1.0 : 0.0);
    vec[offset + 11] = hasReadPhone * (accountCnt > 0 ? 1.0 : 0.0) * hasInternet;

    if (modelType == 'xgboost_binary') {
      double margin = baseMargin;
      for (final tree in trees) {
        dynamic node = tree;
        while (node is Map && !node.containsKey('l')) {
          final fIdx = node['f'] as int;
          final thresh = (node['t'] as num).toDouble();
          final val = vec[fIdx];
          final goYes = val.isNaN ? (node['m'] == 1) : (val < thresh);
          node = goYes ? node['y'] : node['n'];
        }
        margin += (node['l'] as num).toDouble();
      }
      return 1.0 / (1.0 + math.exp(-margin));
    }

    // Fallback for Random Forest JSON if model is retrained with RF winner
    if (trees.isNotEmpty) {
      double sumProb = 0.0;
      for (final tree in trees) {
        dynamic node = tree;
        while (node is Map && !node.containsKey('l')) {
          final fIdx = node['f'] as int;
          final thresh = (node['t'] as num).toDouble();
          node = vec[fIdx] <= thresh ? node['y'] : node['n'];
        }
        sumProb += (node['l'] as num).toDouble();
      }
      return sumProb / trees.length;
    }
    return 0.0;
  }

  ScannedApp scoreApp(Map<String, dynamic> rawApp) {
    final perms = List<String>.from((rawApp['permissions'] as List?) ?? const []);
    final prob = perms.isEmpty ? 0.02 : predictProbability(perms);

    final RiskLevel level;
    if (prob >= 0.70) {
      level = RiskLevel.malicious;
    } else if (prob >= 0.40) {
      level = RiskLevel.suspicious;
    } else {
      level = RiskLevel.safe;
    }

    final details = perms.map(PermissionKnowledgeBase.describe).toList()
      ..sort((a, b) => b.severity.index.compareTo(a.severity.index));

    final dangerousCnt =
        details.where((d) => d.severity == PermissionSeverity.high).length;

    final reasons = _buildReasons(perms.toSet(), dangerousCnt, prob);

    return ScannedApp(
      appName: (rawApp['appName'] ?? rawApp['packageName'] ?? 'Unknown').toString(),
      packageName: (rawApp['packageName'] ?? 'unknown.pkg').toString(),
      versionName: (rawApp['versionName'] ?? '1.0').toString(),
      isSystemApp: rawApp['isSystemApp'] == true,
      installedTime: (rawApp['installedTime'] is int)
          ? rawApp['installedTime'] as int
          : 0,
      iconBytes: rawApp['iconBytes'] as Uint8List?,
      rawPermissions: perms,
      permissionDetails: details,
      malwareProbability: prob,
      riskLevel: level,
      mlReasons: reasons,
      dangerousCount: dangerousCnt,
    );
  }

  List<String> _buildReasons(Set<String> perms, int dangerousCnt, double prob) {
    final reasons = <String>[];
    final hasNet = perms.contains('android.permission.INTERNET');
    final hasSms = perms.contains('android.permission.SEND_SMS') ||
        perms.contains('android.permission.READ_SMS') ||
        perms.contains('android.permission.RECEIVE_SMS');

    if (hasSms && hasNet) {
      reasons.add('Can read or send text messages and connect to the internet (may steal one-time codes or send paid texts)');
    }
    if (perms.contains('android.permission.SYSTEM_ALERT_WINDOW') &&
        perms.contains('android.permission.RECEIVE_BOOT_COMPLETED')) {
      reasons.add('Starts on its own and can show pop-ups over other apps (could fake a login screen)');
    }
    if ((perms.contains('android.permission.RECORD_AUDIO') ||
            perms.contains('android.permission.CAMERA')) &&
        perms.contains('android.permission.ACCESS_FINE_LOCATION') &&
        hasNet) {
      reasons.add('Can use your camera or mic, track your location, and go online');
    }
    if (perms.contains('android.permission.READ_PHONE_STATE') &&
        perms.contains('android.permission.GET_ACCOUNTS') &&
        hasNet) {
      reasons.add('Can see your phone ID, saved accounts, and go online');
    }
    if (perms.contains('android.permission.READ_LOGS')) {
      reasons.add('Can read private activity logs saved on your phone');
    }
    if (perms.contains('com.android.launcher.permission.INSTALL_SHORTCUT') ||
        perms.contains('com.android.launcher.permission.UNINSTALL_SHORTCUT')) {
      reasons.add('Can add or remove icons on your home screen');
    }
    if (dangerousCnt >= 5) {
      reasons.add('Asks for $dangerousCnt sensitive permissions');
    }

    if (reasons.isEmpty || prob < 0.40) {
      if (prob < 0.40) {
        return [
          dangerousCnt > 0
              ? 'Looks safe • Uses $dangerousCnt sensitive permissions'
              : 'Looks safe • Only uses basic permissions',
        ];
      }
      reasons.add('Asks for an unusual mix of permissions — check carefully');
    }
    return reasons;
  }
}
