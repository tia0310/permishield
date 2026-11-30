import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/scan_models.dart';
import '../services/android_scanner_service.dart';
import '../services/ml_classifier.dart';
import '../theme/app_theme.dart';
import '../widgets/app_detail_sheet.dart';
import '../widgets/consent_guard_sheet.dart';
import '../widgets/swiggy_app_card.dart';
import 'about_screen.dart';

enum AppSortMode { riskDesc, nameAsc, permsDesc }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final MlClassifier _classifier = MlClassifier();
  final AndroidScannerService _scanner = AndroidScannerService();
  final TextEditingController _searchController = TextEditingController();

  int _tabIndex = 0;
  bool _loading = true;
  String _searchQuery = '';
  String _activeQuickFilter = 'All';
  AppSortMode _sortMode = AppSortMode.riskDesc;

  GuardStatus _guardStatus = const GuardStatus();
  List<ScannedApp> _apps = [];
  StreamSubscription<String>? _installSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _installSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshGuardAndPending();
    }
  }

  Future<void> _initAll() async {
    await _classifier.loadModel();
    _guardStatus = await _scanner.getAutoScanStatus();

    _installSub = _scanner.installEvents.listen((pkgName) {
      if (!mounted) return;
      _handleNewlyInstalledPackage(pkgName);
    });

    await _runFullScan();
    await _refreshGuardAndPending();
  }

  Future<void> _refreshGuardAndPending() async {
    final status = await _scanner.getAutoScanStatus();
    final pendingPkg = await _scanner.consumePendingScannedPackage();
    if (!mounted) return;
    setState(() => _guardStatus = status);
    if (pendingPkg != null && pendingPkg.isNotEmpty) {
      await _handleNewlyInstalledPackage(pendingPkg);
    }
  }

  Future<void> _runFullScan() async {
    setState(() => _loading = true);
    final rawApps = await _scanner.getInstalledApps();
    final scored = rawApps.map(_classifier.scoreApp).toList();
    if (!mounted) return;
    setState(() {
      _apps = scored;
      _loading = false;
    });
  }

  Future<void> _handleNewlyInstalledPackage(String pkgName) async {
    final raw = await _scanner.getAppByPackage(pkgName);
    if (raw == null || !mounted) return;
    final scored = _classifier.scoreApp(raw);
    setState(() {
      _apps.removeWhere((a) => a.packageName == scored.packageName);
      _apps.insert(0, scored);
    });
    _openAppDetail(scored, isNewInstallPopup: true);
  }

  void _openAppDetail(ScannedApp app, {bool isNewInstallPopup = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AppDetailSheet(
        app: app,
        isNewInstallPopup: isNewInstallPopup,
        onOpenSettings: () => _scanner.openAppSettings(app.packageName),
      ),
    );
  }

  Future<void> _promptEnableAutoGuard() async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ConsentGuardSheet(
        onApprove: () async {
          await _scanner.requestNotificationPermission();
          final updated = await _scanner.setAutoScanConsentAndEnabled(
            consentGranted: true,
            enabled: true,
          );
          if (!mounted) return;
          setState(() => _guardStatus = updated);
          if (!updated.canDrawOverlays) {
            await _scanner.requestOverlayPermission();
          }
        },
      ),
    );
  }

  Future<void> _toggleGuard(bool value) async {
    if (value && !_guardStatus.consentGranted) {
      await _promptEnableAutoGuard();
      return;
    }
    final updated = await _scanner.setAutoScanConsentAndEnabled(
      consentGranted: _guardStatus.consentGranted,
      enabled: value,
    );
    if (!mounted) return;
    setState(() => _guardStatus = updated);
  }

  Future<void> _revokeGuardConsent() async {
    final updated = await _scanner.setAutoScanConsentAndEnabled(
      consentGranted: false,
      enabled: false,
    );
    if (!mounted) return;
    setState(() => _guardStatus = updated);
  }

  List<ScannedApp> get _filteredApps {
    final q = _searchQuery.trim().toLowerCase();
    final list = _apps.where((app) {
      final matchesFilter = switch (_activeQuickFilter) {
        'Malicious' => app.riskLevel == RiskLevel.malicious,
        'Suspicious' => app.riskLevel == RiskLevel.suspicious,
        'Safe' => app.riskLevel == RiskLevel.safe,
        'SMS' => app.rawPermissions.any((p) => p.contains('SMS')),
        'Spyware' => app.rawPermissions.any((p) =>
            p.contains('CAMERA') ||
            p.contains('RECORD_AUDIO') ||
            p.contains('LOCATION')),
        'Overlay' => app.rawPermissions
            .any((p) => p.contains('SYSTEM_ALERT_WINDOW') || p.contains('GET_TASKS')),
        'Boot' => app.rawPermissions.any((p) => p.contains('BOOT_COMPLETED')),
        _ => true,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return app.appName.toLowerCase().contains(q) ||
          app.packageName.toLowerCase().contains(q) ||
          app.riskLevel.label.toLowerCase().contains(q) ||
          app.rawPermissions.any((p) => p.toLowerCase().contains(q));
    }).toList();

    switch (_sortMode) {
      case AppSortMode.riskDesc:
        list.sort((a, b) =>
            b.malwareProbability.compareTo(a.malwareProbability));
      case AppSortMode.nameAsc:
        list.sort((a, b) =>
            a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
      case AppSortMode.permsDesc:
        list.sort((a, b) =>
            b.rawPermissions.length.compareTo(a.rawPermissions.length));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final maliciousCount =
        _apps.where((a) => a.riskLevel == RiskLevel.malicious).length;

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _tabIndex,
          children: [
            _buildScannerHomeTab(),
            _buildThreatsTab(),
            _buildGuardTab(),
            const AboutScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: surface,
          border: Border(top: BorderSide(color: border)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          backgroundColor: surface,
          indicatorColor: AppColors.violetPrimary.withValues(alpha: 0.16),
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.radar_outlined),
              selectedIcon: Icon(Icons.radar_rounded, color: AppColors.violetPrimary),
              label: 'Scanner',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: maliciousCount > 0,
                backgroundColor: AppColors.dangerRed,
                label: Text('$maliciousCount'),
                child: const Icon(Icons.gpp_maybe_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: maliciousCount > 0,
                backgroundColor: AppColors.dangerRed,
                label: Text('$maliciousCount'),
                child: const Icon(Icons.gpp_maybe_rounded,
                    color: AppColors.violetPrimary),
              ),
              label: 'Threats',
            ),
            NavigationDestination(
              icon: Icon(
                _guardStatus.enabled
                    ? Icons.shield_rounded
                    : Icons.shield_outlined,
                color: _guardStatus.enabled ? AppColors.safeGreen : null,
              ),
              selectedIcon: const Icon(Icons.shield_rounded,
                  color: AppColors.violetPrimary),
              label: 'Guard',
            ),
            const NavigationDestination(
              icon: Icon(Icons.info_outline_rounded),
              selectedIcon: Icon(Icons.info_rounded,
                  color: AppColors.violetPrimary),
              label: 'About',
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: SWIGGY-INSPIRED SCANNER HOME
  // -------------------------------------------------------------------------
  Widget _buildScannerHomeTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final filtered = _filteredApps;
    final maliciousCnt =
        _apps.where((a) => a.riskLevel == RiskLevel.malicious).length;
    final suspiciousCnt =
        _apps.where((a) => a.riskLevel == RiskLevel.suspicious).length;
    final safeCnt = _apps.where((a) => a.riskLevel == RiskLevel.safe).length;

    final spotlightApps = _apps
        .where((a) => a.riskLevel != RiskLevel.safe)
        .toList()
      ..sort((a, b) => b.malwareProbability.compareTo(a.malwareProbability));

    return RefreshIndicator(
      color: AppColors.violetPrimary,
      onRefresh: _runFullScan,
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 8)),

          // 1. Clean Sticky Pill Search Bar
          SliverAppBar(
            pinned: true,
            automaticallyImplyLeading: false,
            toolbarHeight: 68,
            backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded,
                        color: AppColors.violetPrimary, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: 'Search for apps',
                          hintStyle:
                              TextStyle(color: textSecondary, fontSize: 14),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        child: Icon(Icons.close_rounded,
                            size: 19, color: textSecondary),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // 2. Clean Premium Scan Summary Card
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.violetPrimary,
                      AppColors.violetDeep,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.violetPrimary.withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                maliciousCnt > 0
                                    ? '$maliciousCnt Harmful & $suspiciousCnt Caution Apps'
                                    : suspiciousCnt > 0
                                        ? '$suspiciousCnt Apps Need Review'
                                        : 'All ${_apps.length} Scanned Apps Look Clean',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19.5,
                                  fontWeight: FontWeight.w900,
                                  height: 1.2,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _loading
                                    ? 'Checking installed apps...'
                                    : 'Tap Scan to check your installed apps',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: _loading ? null : _runFullScan,
                          icon: _loading
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.violetDeep,
                                  ),
                                )
                              : const Icon(Icons.radar_rounded, size: 17),
                          label: const Text(
                            'SCAN',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.violetDeep,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _heroStatPill(
                              'Malicious', maliciousCnt, AppColors.dangerRed),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _heroStatPill(
                              'Caution', suspiciousCnt, AppColors.warnAmber),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _heroStatPill(
                              'Safe', safeCnt, AppColors.safeGreen),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Swiggy Quick Category Carousel ("What's on your mind?" style)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'QUICK SECURITY FILTERS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 90,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _quickCategoryItem('All', Icons.apps_rounded,
                          AppColors.violetPrimary),
                      _quickCategoryItem('Malicious', Icons.gpp_bad_rounded,
                          AppColors.dangerRed),
                      _quickCategoryItem('Suspicious',
                          Icons.warning_amber_rounded, AppColors.warnAmber),
                      _quickCategoryItem(
                          'Safe', Icons.verified_user_rounded, AppColors.safeGreen),
                      _quickCategoryItem('SMS', Icons.sms_failed_rounded,
                          AppColors.dangerRed),
                      _quickCategoryItem('Spyware',
                          Icons.visibility_rounded, AppColors.warnAmber),
                      _quickCategoryItem('Overlay', Icons.layers_rounded,
                          AppColors.violetPrimary),
                      _quickCategoryItem('Boot', Icons.restart_alt_rounded,
                          AppColors.violetLight),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 5. Swiggy Horizontal "Risk Spotlight" Row (hidden while searching so results appear immediately)
          if (spotlightApps.isNotEmpty && _searchQuery.trim().isEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: Row(
                      children: [
                        Text(
                          'HIGH-RISK SPOTLIGHT',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${spotlightApps.length} flagged',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.violetPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 174,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: spotlightApps.take(10).length,
                      itemBuilder: (_, idx) {
                        final app = spotlightApps[idx];
                        return SwiggySpotlightCard(
                          app: app,
                          onTap: () => _openAppDetail(app),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),

          // 6. Swiggy "All Apps to Explore" Header + Sort Chips
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${filtered.length} Installed Apps',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _sortPill('Highest Risk', AppSortMode.riskDesc),
                        const SizedBox(width: 8),
                        _sortPill('Name A-Z', AppSortMode.nameAsc),
                        const SizedBox(width: 8),
                        _sortPill('Most Permissions', AppSortMode.permsDesc),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),

          // 7. Installed App Cards
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.violetPrimary),
              ),
            )
          else if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    !_scanner.isAndroid
                        ? 'Install PermiShield on an Android phone to scan your real installed apps and icons.'
                        : 'No installed apps match your current search or filter.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary, fontSize: 14),
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => SwiggyAppListCard(
                  app: filtered[index],
                  onTap: () => _openAppDetail(filtered[index]),
                ),
                childCount: filtered.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _heroStatPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '$count $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickCategoryItem(String label, IconData icon, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = _activeQuickFilter == label;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    return GestureDetector(
      onTap: () => setState(() => _activeQuickFilter = label),
      child: Container(
        width: 74,
        margin: const EdgeInsets.only(right: 10),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: selected ? AppColors.violetPrimary : surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppColors.violetPrimary
                      : color.withValues(alpha: 0.35),
                  width: selected ? 2 : 1.2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.violetPrimary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                icon,
                color: selected ? Colors.white : color,
                size: 25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.violetPrimary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortPill(String label, AppSortMode mode) {
    final selected = _sortMode == mode;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _sortMode = mode),
      selectedColor: AppColors.violetPrimary.withValues(alpha: 0.16),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: selected ? AppColors.violetPrimary : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: THREATS VIEW
  // -------------------------------------------------------------------------
  Widget _buildThreatsTab() {
    final flagged = _apps
        .where((a) => a.riskLevel != RiskLevel.safe)
        .toList()
      ..sort((a, b) => b.malwareProbability.compareTo(a.malwareProbability));

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Detected Threats & Caution Apps',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'Apps that ask for risky or unusual permissions.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (flagged.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_user_rounded,
                      size: 64, color: AppColors.safeGreen),
                  SizedBox(height: 12),
                  Text(
                    'Zero Malicious or Suspicious Apps Found!',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => SwiggyAppListCard(
                app: flagged[i],
                onTap: () => _openAppDetail(flagged[i]),
              ),
              childCount: flagged.length,
            ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 3: NEW-INSTALL GUARD (EXPLICIT PRIOR USER PERMISSION)
  // -------------------------------------------------------------------------
  Widget _buildGuardTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      children: [
        const Text(
          'Real-Time Install Guard',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          'Checks new apps automatically right after you install them — only when you allow it.',
          style: TextStyle(fontSize: 13.5, height: 1.4, color: textSecondary),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _guardStatus.enabled
                  ? AppColors.safeGreen.withValues(alpha: 0.5)
                  : border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: (_guardStatus.enabled
                              ? AppColors.safeGreen
                              : AppColors.violetPrimary)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _guardStatus.enabled
                          ? Icons.shield_rounded
                          : Icons.shield_outlined,
                      color: _guardStatus.enabled
                          ? AppColors.safeGreen
                          : AppColors.violetPrimary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _guardStatus.enabled
                              ? 'Install Guard Active'
                              : 'Install Guard Off',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _guardStatus.consentGranted
                              ? 'Permission saved on this device'
                              : 'Waiting for your permission',
                          style: TextStyle(fontSize: 12.5, color: textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: _guardStatus.enabled,
                    activeThumbColor: AppColors.safeGreen,
                    onChanged: _toggleGuard,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: border),
              const SizedBox(height: 14),
              _permStatusRow('1. Prior User Consent',
                  _guardStatus.consentGranted, _promptEnableAutoGuard),
              _permStatusRow('2. Display Over Other Apps (Popup)',
                  _guardStatus.canDrawOverlays, _scanner.requestOverlayPermission),
              _permStatusRow(
                  '3. Scan Alert Notifications',
                  _guardStatus.hasNotificationPermission,
                  _scanner.requestNotificationPermission),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: _guardStatus.consentGranted
                    ? OutlinedButton(
                        onPressed: _revokeGuardConsent,
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Revoke Permission',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      )
                    : ElevatedButton(
                        onPressed: _promptEnableAutoGuard,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.violetPrimary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Grant Permission & Enable',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _apps.isEmpty
                      ? null
                      : () {
                          final target = _apps.first;
                          _openAppDetail(target, isNewInstallPopup: true);
                        },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text(
                    'Test Popup',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _permStatusRow(String label, bool ok, VoidCallback onFix) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 19,
            color: ok ? AppColors.safeGreen : AppColors.warnAmber,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          if (!ok)
            TextButton(
              onPressed: onFix,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Allow'),
            )
          else
            const Text(
              'Granted',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.safeGreen,
              ),
            ),
        ],
      ),
    );
  }
}
