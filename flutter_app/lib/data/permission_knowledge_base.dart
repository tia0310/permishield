import '../models/scan_models.dart';

class _PermRule {
  final String title;
  final String category;
  final PermissionSeverity severity;
  final String whyMalicious;

  const _PermRule(this.title, this.category, this.severity, this.whyMalicious);
}

class PermissionKnowledgeBase {
  static const Map<String, _PermRule> _rules = {
    'android.permission.SEND_SMS': _PermRule(
      'Send Text Messages (SMS)',
      'Messages & Charges',
      PermissionSeverity.high,
      'A bad app could send paid texts or spam messages from your number without asking, costing you money.',
    ),
    'android.permission.RECEIVE_SMS': _PermRule(
      'Read Incoming Texts',
      'Messages & Charges',
      PermissionSeverity.high,
      'Lets an app catch incoming text messages, including bank one-time codes (OTPs), before you even see them.',
    ),
    'android.permission.READ_SMS': _PermRule(
      'Read All Your Text Messages',
      'Messages & Charges',
      PermissionSeverity.high,
      'Lets an app read your private chats, password reset codes, and bank text alerts.',
    ),
    'android.permission.WRITE_SMS': _PermRule(
      'Edit or Delete Texts',
      'Messages & Charges',
      PermissionSeverity.high,
      'Lets an app erase bank alerts or hide signs of unauthorized text messages.',
    ),
    'android.permission.RECEIVE_MMS': _PermRule(
      'Receive Picture Messages (MMS)',
      'Messages & Charges',
      PermissionSeverity.high,
      'Lets an app read incoming picture and media messages in the background.',
    ),
    'android.permission.RECEIVE_WAP_PUSH': _PermRule(
      'Read Special Push Messages',
      'Messages & Charges',
      PermissionSeverity.high,
      'Some harmful apps use this to receive hidden instructions or silent carrier messages.',
    ),
    'android.permission.READ_PHONE_STATE': _PermRule(
      'See Phone ID & Call Status',
      'Phone & Calls',
      PermissionSeverity.high,
      'Lets an app see your unique phone ID, phone number, and whether you are currently on a call.',
    ),
    'android.permission.CALL_PHONE': _PermRule(
      'Make Phone Calls',
      'Phone & Calls',
      PermissionSeverity.high,
      'A harmful app could dial paid phone numbers in the background without asking you.',
    ),
    'android.permission.PROCESS_OUTGOING_CALLS': _PermRule(
      'See & Redirect Calls You Make',
      'Phone & Calls',
      PermissionSeverity.high,
      'Lets an app record who you are calling or quietly send your call to a different number.',
    ),
    'android.permission.READ_CALL_LOG': _PermRule(
      'Read Your Call History',
      'Phone & Calls',
      PermissionSeverity.high,
      'Shows who you called, when you called them, and how long you talked.',
    ),
    'android.permission.WRITE_CALL_LOG': _PermRule(
      'Edit Your Call History',
      'Phone & Calls',
      PermissionSeverity.high,
      'Lets an app erase calls from your history so you do not notice them.',
    ),
    'android.permission.RECORD_AUDIO': _PermRule(
      'Use Your Microphone',
      'Camera, Mic & Location',
      PermissionSeverity.high,
      'Lets an app listen and record sound around your phone or record your phone calls.',
    ),
    'android.permission.CAMERA': _PermRule(
      'Use Your Camera',
      'Camera, Mic & Location',
      PermissionSeverity.high,
      'Lets an app take photos or record video. Only apps that truly need a camera should have this.',
    ),
    'android.permission.ACCESS_FINE_LOCATION': _PermRule(
      'Exact GPS Location',
      'Camera, Mic & Location',
      PermissionSeverity.high,
      'Lets an app track your exact street location, home, and daily routes.',
    ),
    'android.permission.ACCESS_COARSE_LOCATION': _PermRule(
      'General Area Location',
      'Camera, Mic & Location',
      PermissionSeverity.medium,
      'Lets an app see your general neighborhood or city using Wi-Fi and mobile towers.',
    ),
    'android.permission.READ_CONTACTS': _PermRule(
      'Read Your Contacts',
      'Personal Info',
      PermissionSeverity.high,
      'Lets an app copy the names, phone numbers, and emails of everyone in your phonebook.',
    ),
    'android.permission.WRITE_CONTACTS': _PermRule(
      'Edit Your Contacts',
      'Personal Info',
      PermissionSeverity.high,
      'Lets an app add fake numbers or change saved contact details.',
    ),
    'android.permission.READ_CALENDAR': _PermRule(
      'Read Your Calendar',
      'Personal Info',
      PermissionSeverity.medium,
      'Shows your saved appointments, reminders, and meeting details.',
    ),
    'android.permission.WRITE_CALENDAR': _PermRule(
      'Add or Edit Calendar Events',
      'Personal Info',
      PermissionSeverity.medium,
      'Lets an app add fake reminders or spam links into your calendar.',
    ),
    'android.permission.GET_ACCOUNTS': _PermRule(
      'See Accounts on This Phone',
      'Accounts & Sign-In',
      PermissionSeverity.high,
      'Lets an app see which Google, email, and social media accounts are signed in on your phone.',
    ),
    'android.permission.MANAGE_ACCOUNTS': _PermRule(
      'Manage Phone Accounts',
      'Accounts & Sign-In',
      PermissionSeverity.high,
      'Lets an app add, remove, or change accounts saved on your phone.',
    ),
    'android.permission.AUTHENTICATE_ACCOUNTS': _PermRule(
      'Handle Account Sign-Ins',
      'Accounts & Sign-In',
      PermissionSeverity.high,
      'Could let an app pretend to be a login service and see your sign-in details.',
    ),
    'android.permission.USE_CREDENTIALS': _PermRule(
      'Use Saved Login Tokens',
      'Accounts & Sign-In',
      PermissionSeverity.high,
      'Lets an app ask for your saved login pass so it can access your account.',
    ),
    'android.permission.READ_SYNC_SETTINGS': _PermRule(
      'View Account Sync Settings',
      'Accounts & Sign-In',
      PermissionSeverity.medium,
      'Shows which cloud services automatically back up or sync your data.',
    ),
    'android.permission.WRITE_SYNC_SETTINGS': _PermRule(
      'Change Account Sync Settings',
      'Accounts & Sign-In',
      PermissionSeverity.medium,
      'Lets an app turn account syncing on or off in the background.',
    ),
    'android.permission.SYSTEM_ALERT_WINDOW': _PermRule(
      'Draw Pop-Ups Over Other Apps',
      'Screen Pop-Ups',
      PermissionSeverity.high,
      'Lets an app show windows on top of other apps. Fake apps use this to place a fake login box over your bank app.',
    ),
    'android.permission.GET_TASKS': _PermRule(
      'See Which Apps Are Open',
      'Screen Pop-Ups',
      PermissionSeverity.high,
      'Lets an app check what app you are using right now, such as a banking or payment app.',
    ),
    'android.permission.RECEIVE_BOOT_COMPLETED': _PermRule(
      'Start Automatically at Turn-On',
      'Background Running',
      PermissionSeverity.medium,
      'Lets an app start by itself every time you turn on or restart your phone.',
    ),
    'android.permission.WRITE_SETTINGS': _PermRule(
      'Change Phone Settings',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app change settings like screen brightness, sound, or timeouts without asking.',
    ),
    'android.permission.WRITE_SECURE_SETTINGS': _PermRule(
      'Change Protected System Settings',
      'Phone Control',
      PermissionSeverity.high,
      'Gives deep control over security and accessibility settings. Normal apps almost never need this.',
    ),
    'android.permission.INSTALL_PACKAGES': _PermRule(
      'Install Apps Silently',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app download and install other apps without your approval.',
    ),
    'android.permission.REQUEST_INSTALL_PACKAGES': _PermRule(
      'Ask to Install Other Apps',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app prompt you to install extra apps from outside the Play Store.',
    ),
    'android.permission.DELETE_PACKAGES': _PermRule(
      'Uninstall Apps',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app ask to remove other apps, including security apps.',
    ),
    'android.permission.READ_LOGS': _PermRule(
      'Read Phone Activity Logs',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app read internal phone logs that can sometimes contain private app details.',
    ),
    'android.permission.KILL_BACKGROUND_PROCESSES': _PermRule(
      'Close Other Running Apps',
      'Phone Control',
      PermissionSeverity.medium,
      'Lets an app force other background apps, including security tools, to stop running.',
    ),
    'android.permission.DISABLE_KEYGUARD': _PermRule(
      'Turn Off Lock Screen',
      'Phone Control',
      PermissionSeverity.high,
      'Lets an app bypass or hide your lock screen.',
    ),
    'android.permission.MOUNT_UNMOUNT_FILESYSTEMS': _PermRule(
      'Manage Storage Drives',
      'Phone Control',
      PermissionSeverity.high,
      'Gives low-level control over storage cards and folders that regular apps rarely need.',
    ),
    'android.permission.READ_EXTERNAL_STORAGE': _PermRule(
      'Read Photos & Downloads',
      'Files & Photos',
      PermissionSeverity.medium,
      'Lets an app open photos, documents, and files saved on your phone.',
    ),
    'android.permission.WRITE_EXTERNAL_STORAGE': _PermRule(
      'Save or Delete Files',
      'Files & Photos',
      PermissionSeverity.medium,
      'Lets an app add, change, or delete files and photos stored on your phone.',
    ),
    'android.permission.MANAGE_EXTERNAL_STORAGE': _PermRule(
      'Access All Files on Phone',
      'Files & Photos',
      PermissionSeverity.high,
      'Gives full access to view, change, or delete almost every file on your phone.',
    ),
    'com.android.launcher.permission.INSTALL_SHORTCUT': _PermRule(
      'Add Home Screen Shortcuts',
      'Home Screen & Ads',
      PermissionSeverity.medium,
      'Ad-heavy apps often use this to put unwanted icons or web links on your home screen.',
    ),
    'com.android.launcher.permission.UNINSTALL_SHORTCUT': _PermRule(
      'Remove Home Screen Shortcuts',
      'Home Screen & Ads',
      PermissionSeverity.medium,
      'Lets an app remove icons from your home screen.',
    ),
    'com.android.browser.permission.READ_HISTORY_BOOKMARKS': _PermRule(
      'Read Web History & Bookmarks',
      'Personal Info',
      PermissionSeverity.high,
      'Shows which websites you have visited and saved in your browser.',
    ),
    'android.permission.INTERNET': _PermRule(
      'Connect to the Internet',
      'Network',
      PermissionSeverity.low,
      'Normal for most apps, though an app needs internet access if it tries to send data off your phone.',
    ),
    'android.permission.ACCESS_NETWORK_STATE': _PermRule(
      'Check Internet Connection',
      'Network',
      PermissionSeverity.low,
      'Lets an app see whether you are online using Wi-Fi or mobile data.',
    ),
    'android.permission.ACCESS_WIFI_STATE': _PermRule(
      'See Wi-Fi Details',
      'Network',
      PermissionSeverity.low,
      'Lets an app see if Wi-Fi is on and check the connected Wi-Fi network.',
    ),
    'android.permission.WAKE_LOCK': _PermRule(
      'Keep Phone Awake',
      'Background Running',
      PermissionSeverity.low,
      'Stops the phone from going to sleep while the app is doing work, such as playing music or running in the background.',
    ),
    'android.permission.VIBRATE': _PermRule(
      'Vibrate Phone',
      'Basic Features',
      PermissionSeverity.low,
      'Normal permission used for alerts and button clicks. Safe on its own.',
    ),
  };

  static PermissionDetail describe(String rawPermission) {
    final shortName = rawPermission.split('.').last;
    final rule = _rules[rawPermission];
    if (rule != null) {
      return PermissionDetail(
        fullName: rawPermission,
        shortName: shortName,
        title: rule.title,
        category: rule.category,
        severity: rule.severity,
        whyMalicious: rule.whyMalicious,
      );
    }

    // Plain-language fallback for unfamiliar or brand-specific permissions
    final upper = rawPermission.toUpperCase();
    if (upper.contains('SMS') ||
        upper.contains('CALL') ||
        upper.contains('CONTACTS') ||
        upper.contains('AUDIO') ||
        upper.contains('CAMERA') ||
        upper.contains('LOCATION') ||
        upper.contains('ACCESSIBILITY') ||
        upper.contains('PACKAGE') ||
        upper.contains('OVERLAY') ||
        upper.contains('ADMIN') ||
        upper.contains('STORAGE') ||
        upper.contains('QUERY_ALL')) {
      return PermissionDetail(
        fullName: rawPermission,
        shortName: shortName,
        title: _humanize(shortName),
        category: 'Sensitive Access',
        severity: PermissionSeverity.high,
        whyMalicious:
            'Lets the app access private personal info or powerful phone controls. Make sure you trust this app and know why it needs it.',
      );
    }

    if (upper.contains('BLUETOOTH') ||
        upper.contains('WIFI') ||
        upper.contains('BOOT') ||
        upper.contains('FOREGROUND') ||
        upper.contains('NOTIFICATION') ||
        upper.contains('BIOMETRIC') ||
        upper.contains('NFC')) {
      return PermissionDetail(
        fullName: rawPermission,
        shortName: shortName,
        title: _humanize(shortName),
        category: 'Extra Features',
        severity: PermissionSeverity.medium,
        whyMalicious:
            'Used for features like Bluetooth, notifications, or running in the background. Usually fine if it matches what the app does.',
      );
    }

    return PermissionDetail(
      fullName: rawPermission,
      shortName: shortName,
      title: _humanize(shortName),
      category: 'Basic Feature',
      severity: PermissionSeverity.low,
      whyMalicious:
          'A routine permission used for normal app features. Low risk on its own.',
    );
  }

  static String _humanize(String raw) {
    return raw
        .toLowerCase()
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
