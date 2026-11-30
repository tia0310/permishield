import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permishield/main.dart';
import 'package:permishield/services/ml_classifier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const scannerChannel = MethodChannel('com.permishield.permishield/scanner');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(scannerChannel, (call) async {
      switch (call.method) {
        case 'getDeviceInfo':
          return {
            'brand': 'Pixel',
            'model': '8 Pro',
            'androidVersion': '15',
            'sdkInt': 35,
          };
        case 'getAutoScanStatus':
          return {
            'consentGranted': false,
            'enabled': false,
            'canDrawOverlays': false,
            'hasNotificationPermission': true,
          };
        case 'getInstalledApps':
          return [
            {
              'appName': 'QuickLoan Cash Pro',
              'packageName': 'com.fake.quickloan.cash',
              'versionName': '2.4.1',
              'isSystemApp': false,
              'installedTime': 1700000000000,
              'permissions': [
                'android.permission.INTERNET',
                'android.permission.READ_SMS',
                'android.permission.RECEIVE_SMS',
                'android.permission.SEND_SMS',
                'android.permission.READ_PHONE_STATE',
                'android.permission.RECEIVE_BOOT_COMPLETED',
                'android.permission.SYSTEM_ALERT_WINDOW',
                'android.permission.GET_TASKS',
                'android.permission.READ_CONTACTS',
              ],
            },
            {
              'appName': 'Notes & To-Do',
              'packageName': 'com.clean.notes.offline',
              'versionName': '3.1.2',
              'isSystemApp': false,
              'installedTime': 1700000000000,
              'permissions': [
                'android.permission.VIBRATE',
                'android.permission.WAKE_LOCK',
              ],
            },
          ];
        case 'consumePendingScannedPackage':
          return null;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(scannerChannel, null);
  });

  test('On-device Dart XGBoost matches Python model probabilities', () async {
    final clf = MlClassifier();
    await clf.loadModel();
    expect(clf.isLoaded, isTrue);

    final p0 = clf.predictProbability([
      'android.permission.INTERNET',
      'android.permission.READ_SMS',
      'android.permission.RECEIVE_SMS',
      'android.permission.SEND_SMS',
      'android.permission.READ_PHONE_STATE',
      'android.permission.RECEIVE_BOOT_COMPLETED',
      'android.permission.SYSTEM_ALERT_WINDOW',
      'android.permission.GET_TASKS',
      'android.permission.READ_CONTACTS',
    ]);
    final p1 = clf.predictProbability([
      'android.permission.VIBRATE',
      'android.permission.WAKE_LOCK',
    ]);
    final p2 = clf.predictProbability([
      'android.permission.INTERNET',
      'android.permission.ACCESS_FINE_LOCATION',
      'android.permission.CAMERA',
      'android.permission.RECORD_AUDIO',
      'android.permission.READ_PHONE_STATE',
      'android.permission.GET_ACCOUNTS',
    ]);

    expect((p0 - 0.95484704).abs(), lessThan(1e-4));
    expect((p1 - 0.00175092).abs(), lessThan(1e-4));
    expect((p2 - 0.01114940).abs(), lessThan(1e-4));
  });

  testWidgets('PermiShieldApp renders clean dashboard, search, and About tab',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PermiShieldApp());
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    expect(find.text('Search for apps'), findsOneWidget);
    expect(find.textContaining('XGBOOST'), findsNothing);
    expect(find.text('ML Lab'), findsNothing);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('QUICK SECURITY FILTERS'), findsOneWidget);
    expect(find.text('QuickLoan Cash Pro'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'Notes');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Notes & To-Do'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Notes & To-Do'), findsOneWidget);
    expect(find.text('QuickLoan Cash Pro'), findsNothing);

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('About PermiShield'), findsOneWidget);
    expect(find.text('Dataset Credits'), findsOneWidget);
  });
}
