import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_locale.dart';
import 'auth_screen.dart';
import 'auth_service.dart';
import 'backend_api.dart';
import 'profile_image_cropper.dart';
import 'settings_screen.dart';
import 'supabase_realtime.dart';
import 'workflow_service.dart';

const _apiBaseUrl = String.fromEnvironment(
  'DEPTCLAIM_API_URL',
  defaultValue: 'https://deptclaim.onrender.com/api',
);
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isNotEmpty != _supabasePublishableKey.isNotEmpty) {
    throw StateError(
      'Configure both SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY, or leave both empty.',
    );
  }

  SupabaseRealtimeBridge? realtimeBridge;
  if (_supabaseUrl.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabasePublishableKey,
    );
    realtimeBridge = SupabaseRealtimeBridge(Supabase.instance.client);
  }

  final preferences = await SharedPreferences.getInstance();
  final api = DeptClaimApiClient(
    baseUrl: _apiBaseUrl,
    preferences: preferences,
  );
  final auth = BackendAuthService(api);
  await auth.restoreSession();
  runApp(
    DeptClaimApp(
      auth: auth,
      workflow: BackendWorkflowService(
        api,
        realtimeRefreshes: realtimeBridge?.refreshes,
      ),
      realtimeBridge: realtimeBridge,
    ),
  );
}

bool _darkMode = false;
Color get _ink => _darkMode ? const Color(0xFFE6EDF7) : const Color(0xFF172B4D);
Color get _muted =>
    _darkMode ? const Color(0xFFA8B3C4) : const Color(0xFF74839A);
Color get _paper =>
    _darkMode ? const Color(0xFF111820) : const Color(0xFFF5F7FA);
const _green = Color(0xFF168A68);
Color get _line =>
    _darkMode ? const Color(0xFF2B3744) : const Color(0xFFE9EDF2);
Color get _surface => _darkMode ? const Color(0xFF1B2632) : Colors.white;
Color get _subtleSurface =>
    _darkMode ? const Color(0xFF24313D) : const Color(0xFFF1F8F5);
Color get _selectedSurface =>
    _darkMode ? const Color(0xFF1D4038) : const Color(0xFFEAF5F0);
Color get _avatarSurface =>
    _darkMode ? const Color(0xFF24463D) : const Color(0xFFE4F2EC);

String _workflowError(
  BuildContext context,
  String thaiPrefix,
  String englishPrefix,
  Object error,
) {
  return '${appText(context, thaiPrefix, englishPrefix)}: $error';
}

class DeptClaimApp extends StatefulWidget {
  const DeptClaimApp({
    super.key,
    required this.auth,
    required this.workflow,
    this.realtimeBridge,
  });

  final DeptClaimAuthService auth;
  final DeptClaimWorkflowService workflow;
  final SupabaseRealtimeBridge? realtimeBridge;

  @override
  State<DeptClaimApp> createState() => _DeptClaimAppState();
}

class _DeptClaimAppState extends State<DeptClaimApp> {
  bool _isDarkMode = false;
  bool _isAuthActionInProgress = false;
  Locale _locale = const Locale('th');
  DeptClaimAccount? _account;
  late final StreamSubscription<DeptClaimAccount?> _accountSubscription;

  @override
  void initState() {
    super.initState();
    _account = widget.auth.currentAccount;
    unawaited(_loadPreferences());
    _accountSubscription = widget.auth.accountChanges.listen((account) {
      if (mounted) setState(() => _account = account);
    });
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _isDarkMode = preferences.getBool('dark_mode') ?? false;
        _locale = Locale(preferences.getString('app_language') ?? 'th');
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not load app preferences: $error\n$stackTrace');
    }
  }

  Future<void> _setDarkMode(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setBool('dark_mode', enabled)) {
      throw StateError('Could not save theme preference.');
    }
    if (mounted) setState(() => _isDarkMode = enabled);
  }

  Future<void> _setLocale(Locale locale) async {
    if (locale.languageCode != 'th' && locale.languageCode != 'en') {
      throw ArgumentError.value(locale, 'locale', 'Unsupported language.');
    }
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString('app_language', locale.languageCode)) {
      throw StateError('Could not save language preference.');
    }
    if (mounted) setState(() => _locale = locale);
  }

  Future<void> _toggleDarkMode() async {
    try {
      await _setDarkMode(!_isDarkMode);
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not save theme preference: $error\n$stackTrace');
    }
  }

  @override
  void dispose() {
    unawaited(_accountSubscription.cancel());
    unawaited(widget.realtimeBridge?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _darkMode = _isDarkMode;
    return MaterialApp(
      title: 'DeptClaim',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      locale: _locale,
      supportedLocales: const [Locale('th'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _account == null || _isAuthActionInProgress
          ? AuthScreen(
              auth: widget.auth,
              onThemeToggle: () => unawaited(_toggleDarkMode()),
              onAuthActionChanged: (inProgress) =>
                  setState(() => _isAuthActionInProgress = inProgress),
            )
          : DeptClaimHome(
              auth: widget.auth,
              workflow: widget.workflow,
              account: _account!,
              isDarkMode: _isDarkMode,
              locale: _locale,
              onThemeChanged: _setDarkMode,
              onLocaleChanged: _setLocale,
            ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF34424F)
        : const Color(0xFFE2E9E7);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF111820)
          : const Color(0xFFF5F7FA),
      colorScheme: ColorScheme.fromSeed(
        seedColor: _green,
        brightness: brightness,
        surface: isDark ? const Color(0xFF1B2632) : Colors.white,
      ),
      fontFamily: 'Noto Sans Thai',
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF202C37) : const Color(0xFFF7F9FA),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _green, width: 1.5),
        ),
      ),
      textTheme: TextTheme(
        headlineSmall: TextStyle(
          color: isDark ? const Color(0xFFE6EDF7) : const Color(0xFF172B4D),
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          color: isDark ? const Color(0xFFE6EDF7) : const Color(0xFF172B4D),
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: TextStyle(
          color: isDark ? const Color(0xFFE6EDF7) : const Color(0xFF172B4D),
        ),
        bodySmall: TextStyle(
          color: isDark ? const Color(0xFFA8B3C4) : const Color(0xFF74839A),
        ),
      ),
    );
  }
}

class DeptClaimHome extends StatefulWidget {
  const DeptClaimHome({
    super.key,
    required this.auth,
    required this.workflow,
    required this.account,
    required this.isDarkMode,
    required this.locale,
    required this.onThemeChanged,
    required this.onLocaleChanged,
  });

  final DeptClaimAuthService auth;
  final DeptClaimWorkflowService workflow;
  final DeptClaimAccount account;
  final bool isDarkMode;
  final Locale locale;
  final Future<void> Function(bool) onThemeChanged;
  final Future<void> Function(Locale) onLocaleChanged;

  @override
  State<DeptClaimHome> createState() => _DeptClaimHomeState();
}

class _DeptClaimHomeState extends State<DeptClaimHome> {
  int _selectedPage = 0;
  String _search = '';
  bool _isSearchExpanded = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String? _avatarUrl;
  List<MaterialRequest> _requests = [];
  List<DeptClaimNotification> _notifications = [];
  List<MaterialOption> _materials = [];
  String _role = 'staff';
  bool _isLoadingRequests = true;
  bool _isLoadingMaterials = true;
  String? _materialError;
  String? _requestError;
  String? _notificationError;
  String? _roleError;
  late final StreamSubscription<List<MaterialRequest>> _requestSubscription;
  late final StreamSubscription<List<DeptClaimNotification>>
  _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _avatarUrl = widget.account.avatarUrl;
    _requestSubscription = widget.workflow.requests().listen(
      (requests) {
        if (!mounted) return;
        setState(() {
          _requests = requests;
          _isLoadingRequests = false;
          _requestError = null;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted) return;
        setState(() {
          _isLoadingRequests = false;
          _requestError = _workflowError(
            context,
            'โหลดรายการเบิกไม่สำเร็จ',
            'Could not load requests',
            error,
          );
        });
      },
    );
    _notificationSubscription = widget.workflow.notifications().listen(
      (notifications) {
        if (!mounted) return;
        setState(() {
          _notifications = notifications;
          _notificationError = null;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted) return;
        setState(
          () => _notificationError = _workflowError(
            context,
            'โหลดการแจ้งเตือนไม่สำเร็จ',
            'Could not load notifications',
            error,
          ),
        );
      },
    );
    unawaited(_loadRole());
    unawaited(_loadMaterials());
  }

  Future<void> _loadRole() async {
    try {
      final role = await widget.workflow.currentRole();
      if (!mounted) return;
      setState(() {
        _role = role;
        _roleError = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(
        () => _roleError = _workflowError(
          context,
          'โหลดสิทธิ์ผู้ใช้ไม่สำเร็จ',
          'Could not load user role',
          error,
        ),
      );
    }
  }

  Future<void> _loadMaterials() async {
    try {
      final materials = await widget.workflow.materials();
      if (!mounted) return;
      setState(() {
        _materials = materials;
        _isLoadingMaterials = false;
        _materialError = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingMaterials = false;
        _materialError = '$error';
      });
    }
  }

  @override
  void didUpdateWidget(covariant DeptClaimHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.id != widget.account.id ||
        oldWidget.account.avatarUrl != widget.account.avatarUrl) {
      _avatarUrl = widget.account.avatarUrl;
    }
  }

  @override
  void dispose() {
    unawaited(_requestSubscription.cancel());
    unawaited(_notificationSubscription.cancel());
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  List<({String label, IconData icon})> _navItems(BuildContext context) => [
    (
      label: appText(context, 'ภาพรวม', 'Dashboard'),
      icon: Icons.grid_view_rounded,
    ),
    (
      label: appText(context, 'รายการเบิก', 'Requests'),
      icon: Icons.receipt_long_rounded,
    ),
    (
      label: appText(context, 'คลังวัสดุ', 'Inventory'),
      icon: Icons.inventory_2_outlined,
    ),
    (
      label: appText(context, 'รายงาน', 'Reports'),
      icon: Icons.bar_chart_rounded,
    ),
  ];

  List<MaterialRequest> get _filteredRequests {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return _requests;
    return _requests
        .where(
          (request) =>
              request.code.toLowerCase().contains(query) ||
              request.item.toLowerCase().contains(query) ||
              request.requester.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _showRequestDialog() async {
    final draft = await showDialog<RequestDraft>(
      context: context,
      builder: (context) => NewRequestDialog(workflow: widget.workflow),
    );
    if (draft == null || !mounted) return;
    try {
      final request = await widget.workflow.createRequest(
        item: draft.item,
        category: draft.category,
        quantity: draft.quantity,
        unit: draft.unit,
        materialId: draft.materialId,
        price: draft.price,
        note: draft.note,
      );
      if (!mounted) return;
      setState(() {
        _requests = [
          request,
          ..._requests.where((item) => item.id != request.id),
        ];
        _selectedPage = 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${appText(context, 'ส่งคำขอ', 'Request')} ${request.code} ${appText(context, 'เรียบร้อยแล้ว', 'submitted.')}'
                .trim(),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on Exception catch (error) {
      if (mounted) {
        _showAccountError(
          '${appText(context, 'ส่งคำขอไม่สำเร็จ', 'Could not submit request')}: $error',
        );
      }
    }
  }

  Future<void> _updateRequestStatus(
    MaterialRequest request,
    RequestStatus status,
  ) async {
    try {
      await widget.workflow.updateRequestStatus(request.id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appText(context, 'อัปเดตสถานะคำขอแล้ว', 'Request status updated.'),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on Exception catch (error) {
      if (mounted) {
        _showAccountError(
          '${appText(context, 'อัปเดตสถานะไม่สำเร็จ', 'Could not update status')}: $error',
        );
      }
    }
  }

  Future<void> _showNotifications() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => NotificationPanel(
        notifications: _notifications,
        error: _notificationError,
        onSelected: (notification) {
          Navigator.pop(sheetContext);
          unawaited(_openNotification(notification));
        },
      ),
    );
  }

  Future<void> _openNotification(DeptClaimNotification notification) async {
    if (notification.readAt == null) {
      try {
        await widget.workflow.markNotificationRead(notification.id);
      } on Exception catch (error) {
        if (mounted) {
          _showAccountError(
            '${appText(context, 'ทำเครื่องหมายว่าอ่านแล้วไม่สำเร็จ', 'Could not mark notification as read')}: $error',
          );
        }
      }
    }
    if (mounted) setState(() => _selectedPage = 1);
  }

  Widget _requestActions(MaterialRequest request) {
    final actions = <(RequestStatus status, String label)>[];
    if (request.status == RequestStatus.pending &&
        (_role == 'approver' || _role == 'admin')) {
      actions.add((
        RequestStatus.approved,
        appText(context, 'อนุมัติ', 'Approve'),
      ));
      actions.add((
        RequestStatus.rejected,
        appText(context, 'ไม่อนุมัติ', 'Reject'),
      ));
    }
    if (request.status == RequestStatus.approved &&
        (_role == 'finance' || _role == 'admin')) {
      actions.add((
        RequestStatus.paid,
        appText(context, 'บันทึกว่าจ่ายแล้ว', 'Mark as paid'),
      ));
    }
    if (actions.isEmpty) return const SizedBox(width: 26);

    return PopupMenuButton<RequestStatus>(
      tooltip: appText(context, 'ดำเนินการกับคำขอ', 'Request actions'),
      onSelected: (status) => _updateRequestStatus(request, status),
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(value: action.$1, child: Text(action.$2)),
      ],
      icon: Icon(Icons.more_horiz_rounded, color: _muted, size: 19),
    );
  }

  Future<void> _changeAvatar() async {
    try {
      final image = await pickCroppedProfileImage(
        context,
        picker: ImagePicker(),
      );
      if (image == null) return;
      final avatarUrl = await widget.auth.updateAvatar(image);
      if (!mounted) return;
      setState(() => _avatarUrl = avatarUrl);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appText(
              context,
              'อัปเดตรูปโปรไฟล์เรียบร้อยแล้ว',
              'Profile photo updated.',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on DeptClaimApiException catch (error) {
      if (!mounted) return;
      _showAccountError(_avatarStorageError(error));
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showAccountError(
        '${appText(context, 'เปิดรูปภาพไม่สำเร็จ', 'Could not open photo')}: ${error.message}',
      );
    }
  }

  Future<void> _showSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => SettingsScreen(
          auth: widget.auth,
          account: widget.account,
          isDarkMode: widget.isDarkMode,
          locale: widget.locale,
          onThemeChanged: widget.onThemeChanged,
          onLocaleChanged: widget.onLocaleChanged,
          onAvatarChanged: (url) {
            if (mounted) setState(() => _avatarUrl = url);
          },
        ),
      ),
    );
  }

  Future<void> _toggleTheme() async {
    try {
      await widget.onThemeChanged(!_darkMode);
    } on Exception catch (error) {
      if (mounted) {
        _showAccountError(
          appText(context, 'บันทึกธีมไม่สำเร็จ', 'Could not save theme') +
              ': $error',
        );
      }
    }
  }

  Future<void> _signOut() async {
    try {
      await widget.auth.signOut();
    } on Exception catch (error) {
      if (!mounted) return;
      _showAccountError(
        '${appText(context, 'ออกจากระบบไม่สำเร็จ', 'Could not sign out')}: $error',
      );
    }
  }

  void _showAccountError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  String _avatarStorageError(DeptClaimApiException error) {
    return '${appText(context, 'อัปโหลดรูปไม่สำเร็จ', 'Could not upload photo')}: ${error.message}';
  }

  void _showAccountDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appText(context, 'บัญชีของฉัน', 'My account')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ProfileAvatar(
              name: widget.account.displayName,
              imageUrl: _avatarUrl,
              radius: 38,
            ),
            const SizedBox(height: 12),
            Text(
              widget.account.displayName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              widget.account.email,
              style: TextStyle(color: _muted, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _changeAvatar();
            },
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
            label: Text(appText(context, 'เปลี่ยนรูป', 'Change photo')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _signOut();
            },
            child: Text(appText(context, 'ออกจากระบบ', 'Sign out')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (isDesktop) _buildSidebar(),
            Expanded(
              child: Column(
                children: [
                  _buildTopBar(isDesktop),
                  Expanded(
                    child: _selectedPage == 2
                        ? _buildInventoryPage()
                        : _selectedPage == 3
                        ? _buildReportsPage(isDesktop)
                        : _buildDashboard(isDesktop),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: isDesktop ? null : _buildBottomNavigation(),
      floatingActionButton: isDesktop
          ? FloatingActionButton.extended(
              onPressed: _showRequestDialog,
              backgroundColor: _green,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: Text(appText(context, 'สร้างรายการเบิก', 'New request')),
            )
          : null,
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 264,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(20, 26, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Brand(),
          const SizedBox(height: 42),
          Padding(
            padding: EdgeInsets.only(left: 12, bottom: 12),
            child: Text(
              appText(context, 'เมนูหลัก', 'Main menu'),
              style: TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (var index = 0; index < _navItems(context).length; index++)
            _navButton(index),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _subtleSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.help_outline_rounded, color: _green, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    appText(context, 'ต้องการความช่วยเหลือ?', 'Need help?'),
                    style: TextStyle(color: _ink, fontSize: 12),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: _muted, size: 18),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Divider(color: _line),
          ListTile(
            contentPadding: EdgeInsets.symmetric(horizontal: 4),
            leading: _ProfileAvatar(
              name: widget.account.displayName,
              imageUrl: _avatarUrl,
              radius: 19,
            ),
            title: Text(
              widget.account.displayName,
              style: TextStyle(fontSize: 13),
            ),
            subtitle: Text(
              widget.account.email,
              style: TextStyle(fontSize: 11),
            ),
            trailing: Icon(Icons.more_horiz_rounded, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _navButton(int index) {
    final selected = _selectedPage == index;
    final item = _navItems(context)[index];
    final pendingCount = _requests
        .where((request) => request.status == RequestStatus.pending)
        .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? _selectedSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected
                ? _green.withValues(alpha: 0.12)
                : Colors.transparent,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => setState(() => _selectedPage = index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 3,
                    height: 22,
                    decoration: BoxDecoration(
                      color: selected ? _green : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Icon(item.icon, size: 20, color: selected ? _green : _muted),
                  const SizedBox(width: 12),
                  Text(
                    item.label,
                    style: TextStyle(
                      color: selected ? _green : _muted,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (index == 1 && pendingCount > 0) ...[
                    const Spacer(),
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? _green : _subtleSurface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$pendingCount',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected ? Colors.white : _green,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isDesktop) {
    final unreadCount = _notifications
        .where((notification) => notification.readAt == null)
        .length;
    final isNarrow = MediaQuery.sizeOf(context).width < 480;
    final iconConstraints = isDesktop
        ? null
        : const BoxConstraints.tightFor(width: 44, height: 44);
    return Container(
      height: 74,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 32 : 18),
      decoration: BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => ClipRect(
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.12, 0),
              end: Offset.zero,
            ).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
        ),
        child: Row(
          key: ValueKey('$isDesktop-$_isSearchExpanded'),
          children: [
            if (!isDesktop && _isSearchExpanded) ...[
              Expanded(
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: _paper,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: _buildSearchField(),
                ),
              ),
              IconButton(
                tooltip: appText(context, 'ปิดการค้นหา', 'Close search'),
                onPressed: _toggleSearch,
                icon: Icon(Icons.close_rounded, color: _muted),
              ),
            ] else ...[
              if (!isDesktop) ...[
                _Brand(compact: true, iconOnly: isNarrow),
                const Spacer(),
              ] else ...[
                Text(
                  _selectedPage == 2
                      ? appText(context, 'คลังวัสดุ', 'Inventory')
                      : _navItems(context)[_selectedPage].label,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
              ],
              if (!isNarrow)
                IconButton(
                  key: const ValueKey('theme-toggle'),
                  constraints: iconConstraints,
                  tooltip: _darkMode
                      ? appText(
                          context,
                          'เปลี่ยนเป็นธีมสว่าง',
                          'Switch to light theme',
                        )
                      : appText(
                          context,
                          'เปลี่ยนเป็นธีมมืด',
                          'Switch to dark theme',
                        ),
                  onPressed: _toggleTheme,
                  icon: Icon(
                    _darkMode
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded,
                    color: _muted,
                    size: 20,
                  ),
                ),
              Container(
                width: isDesktop ? 280 : 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _paper,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: isDesktop
                    ? _buildSearchField()
                    : IconButton(
                        tooltip: appText(context, 'ค้นหา', 'Search'),
                        constraints: iconConstraints,
                        onPressed: _toggleSearch,
                        icon: Icon(
                          Icons.search_rounded,
                          color: _muted,
                          size: 20,
                        ),
                      ),
              ),
              SizedBox(width: isDesktop ? 12 : 4),
              IconButton(
                constraints: iconConstraints,
                tooltip: appText(context, 'การแจ้งเตือน', 'Notifications'),
                onPressed: _showNotifications,
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text('$unreadCount'),
                  smallSize: 8,
                  backgroundColor: Color(0xFFE76F51),
                  child: Icon(
                    Icons.notifications_none_rounded,
                    color: _muted,
                    size: 22,
                  ),
                ),
              ),
              SizedBox(width: isDesktop ? 8 : 2),
              IconButton(
                key: const ValueKey('settings-button'),
                constraints: iconConstraints,
                tooltip: appText(context, 'การตั้งค่า', 'Settings'),
                onPressed: _showSettings,
                icon: Icon(Icons.settings_outlined, color: _muted, size: 21),
              ),
              IconButton(
                constraints: iconConstraints,
                tooltip: appText(context, 'บัญชีของฉัน', 'My account'),
                onPressed: _showAccountDialog,
                icon: _ProfileAvatar(
                  name: widget.account.displayName,
                  imageUrl: _avatarUrl,
                  radius: 17,
                ),
              ),
              if (isDesktop) ...[
                const SizedBox(width: 1),
                Text(
                  widget.account.displayName,
                  style: TextStyle(color: _ink, fontSize: 12),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      key: const ValueKey('request-search-field'),
      controller: _searchController,
      focusNode: _searchFocusNode,
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => _search = value),
      decoration: InputDecoration(
        hintText: appText(
          context,
          'ชื่อวัสดุ เลขที่ หรือผู้เบิก',
          'Item, request number, or requester',
        ),
        prefixIcon: Icon(Icons.search_rounded, size: 20),
        suffixIcon: _search.isEmpty
            ? null
            : IconButton(
                tooltip: appText(context, 'ล้างคำค้น', 'Clear search'),
                onPressed: _searchController.clear,
                icon: Icon(Icons.close_rounded, size: 18),
              ),
        border: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(vertical: 11),
      ),
    );
  }

  void _toggleSearch() {
    if (_isSearchExpanded) {
      _searchFocusNode.unfocus();
      setState(() => _isSearchExpanded = false);
      return;
    }

    setState(() => _isSearchExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  Widget _buildBottomNavigation() {
    final navItems = _navItems(context);
    return BottomNavigationBar(
      currentIndex: _selectedPage > 3 ? 3 : _selectedPage,
      onTap: (index) {
        if (index == navItems.length) {
          _showRequestDialog();
          return;
        }
        setState(() => _selectedPage = index);
      },
      type: BottomNavigationBarType.fixed,
      backgroundColor: _surface,
      selectedItemColor: _green,
      unselectedItemColor: _muted,
      selectedFontSize: 10,
      unselectedFontSize: 10,
      items: [
        for (final item in navItems)
          BottomNavigationBarItem(icon: Icon(item.icon), label: item.label),
        BottomNavigationBarItem(
          icon: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: _green, shape: BoxShape.circle),
            child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
          ),
          label: appText(context, 'เบิกใหม่', 'New'),
        ),
      ],
    );
  }

  Widget _buildDashboard(bool isDesktop) {
    final isRequestsPage = _selectedPage == 1;
    final horizontalPadding = isDesktop ? 32.0 : 18.0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        26,
        horizontalPadding,
        96,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcome(),
              if (!isRequestsPage) ...[
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 1000
                        ? 4
                        : constraints.maxWidth >= 600
                        ? 2
                        : 1;
                    return GridView.count(
                      crossAxisCount: columns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: columns == 1 ? 3.0 : 1.75,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _StatCard(
                          title: appText(
                            context,
                            'รายการรออนุมัติ',
                            'Pending requests',
                          ),
                          value: _requests
                              .where(
                                (request) =>
                                    request.status == RequestStatus.pending,
                              )
                              .length
                              .toString(),
                          note: appText(
                            context,
                            'ต้องดำเนินการ',
                            'Needs review',
                          ),
                          icon: Icons.pending_actions_rounded,
                          color: Color(0xFFE4A11B),
                          background: Color(0xFFFFF5DF),
                        ),
                        _StatCard(
                          title: appText(
                            context,
                            'อนุมัติแล้วเดือนนี้',
                            'Approved this month',
                          ),
                          value: _requests
                              .where(
                                (request) =>
                                    request.status == RequestStatus.approved,
                              )
                              .length
                              .toString(),
                          note: appText(
                            context,
                            'รายการอนุมัติแล้ว',
                            'Approved requests',
                          ),
                          icon: Icons.task_alt_rounded,
                          color: _green,
                          background: Color(0xFFE7F5EF),
                        ),
                        _StatCard(
                          title: appText(
                            context,
                            'วัสดุในคลัง',
                            'Catalog items',
                          ),
                          value: _materials.length.toString(),
                          note: appText(
                            context,
                            'รายการวัสดุในระบบ',
                            'Items in the catalog',
                          ),
                          icon: Icons.inventory_2_outlined,
                          color: Color(0xFFDB6B43),
                          background: Color(0xFFFFEFE8),
                        ),
                        _StatCard(
                          title: appText(
                            context,
                            'คำขอทั้งหมด',
                            'Total requests',
                          ),
                          value: _requests.length.toString(),
                          note: appText(
                            context,
                            'รายการในระบบ',
                            'In the system',
                          ),
                          icon: Icons.payments_outlined,
                          color: Color(0xFF5C73C6),
                          background: Color(0xFFEEF0FF),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],
              if (_notificationError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _notificationError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              _buildRequestsPanel(isDesktop),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcome() {
    final title = switch (_selectedPage) {
      1 => appText(context, 'รายการเบิกวัสดุ', 'Material requests'),
      2 => appText(context, 'คลังวัสดุ', 'Inventory'),
      _ => appText(
        context,
        'สวัสดี, ${widget.account.displayName} 👋',
        'Hello, ${widget.account.displayName} 👋',
      ),
    };
    final subtitle = switch (_selectedPage) {
      1 => appText(
        context,
        'ติดตามสถานะและจัดการคำขอเบิกของแผนก',
        'Track and manage department requests.',
      ),
      2 => appText(
        context,
        'เลือกชมรายการวัสดุและราคามาตรฐานของแผนก',
        'Browse department supplies and standard prices.',
      ),
      _ => appText(
        context,
        'จัดการคำขอเบิกวัสดุของแผนกได้ในที่เดียว',
        'A clearer view of your department supplies.',
      ),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF073B35), Color(0xFF08765B), Color(0xFF14936E)],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF08765B).withValues(alpha: 0.20),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: wide ? 115 : -48,
                top: -90,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 34,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: wide ? 168 : 36,
                bottom: -96,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFC9A85B).withValues(alpha: 0.14),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(wide ? 28 : 22),
                child: wide
                    ? Row(
                        children: [
                          Expanded(child: _welcomeCopy(title, subtitle, wide)),
                          const SizedBox(width: 22),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 66,
                                height: 66,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.17),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.receipt_long_rounded,
                                  color: Color(0xFFFFD988),
                                  size: 34,
                                ),
                              ),
                              const SizedBox(height: 20),
                              _welcomeAction(wide: true),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _welcomeCopy(title, subtitle, wide),
                          const SizedBox(height: 18),
                          _welcomeAction(wide: false),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _welcomeCopy(String title, String subtitle, bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFFFFD988),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'DEPTCLAIM  ·  ${appText(context, 'ระบบเบิกวัสดุ', 'SUPPLY CLAIMS')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.76),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          title,
          maxLines: wide ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 26 : 22,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 12,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _welcomeAction({required bool wide}) {
    return FilledButton.icon(
      onPressed: wide
          ? () => setState(() => _selectedPage = 3)
          : _showRequestDialog,
      icon: Icon(wide ? Icons.bar_chart_rounded : Icons.add_rounded, size: 18),
      label: Text(
        wide
            ? appText(context, 'ดูรายงาน', 'View reports')
            : appText(context, 'สร้างคำขอเบิก', 'New request'),
      ),
      style: FilledButton.styleFrom(
        foregroundColor: const Color(0xFF075B46),
        backgroundColor: const Color(0xFFFFD988),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    );
  }

  Widget _buildReportsPage(bool isDesktop) {
    final totalAmount = _requests.fold<double>(
      0,
      (total, request) => total + request.total,
    );
    final paidRequests = _requests
        .where((request) => request.status == RequestStatus.paid)
        .toList(growable: false);
    final paidAmount = paidRequests.fold<double>(
      0,
      (total, request) => total + request.total,
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        isDesktop ? 32 : 18,
        26,
        isDesktop ? 32 : 18,
        96,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appText(context, 'รายงานการเบิก', 'Request reports'),
                style: TextStyle(
                  color: _ink,
                  fontSize: isDesktop ? 24 : 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                appText(
                  context,
                  'สรุปยอดเงินและสัดส่วนคำขอแยกตามสถานะ',
                  'Amounts and request distribution by status.',
                ),
                style: TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _darkMode ? 0.12 : 0.035,
                      ),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildReportAmount(
                        appText(context, 'ยอดคำขอรวม', 'Total requested'),
                        totalAmount,
                        appText(
                          context,
                          '${_requests.length} คำขอ',
                          '${_requests.length} requests',
                        ),
                        Icons.summarize_outlined,
                      ),
                    ),
                    Container(width: 1, height: 66, color: _line),
                    const SizedBox(width: 18),
                    Expanded(
                      child: _buildReportAmount(
                        appText(context, 'ยอดที่จ่ายแล้ว', 'Total paid'),
                        paidAmount,
                        appText(
                          context,
                          '${paidRequests.length} คำขอ',
                          '${paidRequests.length} requests',
                        ),
                        Icons.payments_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _darkMode ? 0.12 : 0.035,
                      ),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appText(
                        context,
                        'สัดส่วนคำขอตามสถานะ',
                        'Requests by status',
                      ),
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      appText(
                        context,
                        'จำนวนคำขอและยอดเงินในแต่ละสถานะ',
                        'Request count and amount for each status.',
                      ),
                      style: TextStyle(color: _muted, fontSize: 11),
                    ),
                    const SizedBox(height: 16),
                    if (_roleError != null)
                      Text(
                        _roleError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    else if (_requestError != null)
                      Text(
                        _requestError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    else if (_isLoadingRequests && _requests.isEmpty)
                      const Center(child: CircularProgressIndicator())
                    else if (_requests.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: Text(
                            appText(
                              context,
                              'ยังไม่มีข้อมูลสำหรับรายงาน',
                              'No report data yet.',
                            ),
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                      )
                    else
                      for (final status in RequestStatus.values)
                        _buildReportStatusRow(status),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportAmount(
    String title,
    double amount,
    String note,
    IconData icon,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: _green),
            const SizedBox(width: 7),
            Expanded(
              child: Text(title, style: TextStyle(color: _muted, fontSize: 11)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '${amount.toStringAsFixed(2)} บาท',
          style: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(note, style: TextStyle(color: _muted, fontSize: 10)),
      ],
    );
  }

  Widget _buildReportStatusRow(RequestStatus status) {
    final statusInfo = _statusDetails(status);
    final requests = _requests.where((request) => request.status == status);
    final count = requests.length;
    final amount = requests.fold<double>(
      0,
      (total, request) => total + request.total,
    );
    final share = _requests.isEmpty ? 0.0 : count / _requests.length;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: _StatusPill(
              label: statusInfo.label,
              color: statusInfo.color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        appText(context, '$count คำขอ', '$count requests'),
                        style: TextStyle(color: _muted, fontSize: 10),
                      ),
                    ),
                    Text(
                      '${amount.toStringAsFixed(2)} บาท',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 7,
                    backgroundColor: _line,
                    color: statusInfo.color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsPanel(bool isDesktop) {
    final requests = _filteredRequests;
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appText(context, 'รายการเบิกล่าสุด', 'Recent requests'),
                        style: TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        appText(
                          context,
                          'ติดตามความเคลื่อนไหวการเบิกวัสดุ',
                          'Follow the latest request activity.',
                        ),
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _selectedPage = 1),
                  child: Text(
                    appText(context, 'ดูทั้งหมด', 'View all'),
                    style: TextStyle(color: _green, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          if (_roleError != null)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                _roleError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            )
          else if (_requestError != null)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                _requestError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            )
          else if (_isLoadingRequests && requests.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            )
          else if (isDesktop)
            _buildRequestTable(requests)
          else ...[
            Divider(height: 1, color: _line),
            if (requests.isEmpty)
              _emptyState()
            else
              for (final request in requests.take(4)) _requestCard(request),
          ],
        ],
      ),
    );
  }

  Widget _buildRequestTable(List<MaterialRequest> requests) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          color: _darkMode ? const Color(0xFF202C37) : const Color(0xFFF9FAFC),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: _TableLabel(
                  appText(context, 'เลขที่ / วันที่', 'Request / date'),
                ),
              ),
              Expanded(
                flex: 3,
                child: _TableLabel(appText(context, 'รายการวัสดุ', 'Item')),
              ),
              Expanded(
                flex: 2,
                child: _TableLabel(appText(context, 'ผู้เบิก', 'Requester')),
              ),
              Expanded(
                flex: 1,
                child: _TableLabel(appText(context, 'จำนวน', 'Quantity')),
              ),
              Expanded(
                flex: 2,
                child: _TableLabel(appText(context, 'สถานะ', 'Status')),
              ),
              SizedBox(width: 26),
            ],
          ),
        ),
        if (requests.isEmpty)
          _emptyState()
        else
          for (final request in requests.take(5)) _requestTableRow(request),
      ],
    );
  }

  Widget _requestTableRow(MaterialRequest request) {
    final status = _statusDetails(request.status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.code,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  request.date,
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.item,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  request.category,
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              request.requester,
              style: TextStyle(color: _ink, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${request.quantity} ${request.unit}',
              style: TextStyle(color: _ink, fontSize: 11),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _StatusPill(label: status.label, color: status.color),
            ),
          ),
          _requestActions(request),
        ],
      ),
    );
  }

  Widget _requestCard(MaterialRequest request) {
    final status = _statusDetails(request.status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _darkMode
                  ? const Color(0xFF24313D)
                  : const Color(0xFFF0F4F7),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.inventory_2_outlined, color: _muted, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.item,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${request.code} · ${request.date}',
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
                const SizedBox(height: 8),
                _StatusPill(label: status.label, color: status.color),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${request.quantity} ${request.unit}',
            style: TextStyle(
              color: _ink,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          _requestActions(request),
        ],
      ),
    );
  }

  Widget _buildInventoryPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcome(),
              const SizedBox(height: 22),
              if (_isLoadingMaterials)
                const Center(child: CircularProgressIndicator())
              else if (_materialError != null)
                Text(
                  _materialError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              else if (_materials.isEmpty)
                _emptyState()
              else
                for (final material in _materials)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: material.category == 'อื่นๆ'
                            ? const Color(0xFFC9A85B).withValues(alpha: 0.3)
                            : _line,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: _darkMode ? 0.10 : 0.025,
                          ),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: _selectedSurface,
                          child: Icon(
                            Icons.inventory_2_outlined,
                            color: _green,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                material.name,
                                style: TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                material.category,
                                style: TextStyle(color: _muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${material.price.toStringAsFixed(2)} / ${material.unit}',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, color: _muted, size: 28),
          SizedBox(height: 8),
          Text(
            appText(
              context,
              'ไม่พบรายการที่ค้นหา',
              'No matching requests found.',
            ),
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  ({String label, Color color}) _statusDetails(RequestStatus status) {
    return switch (status) {
      RequestStatus.pending => (
        label: appText(context, 'รออนุมัติ', 'Pending'),
        color: _darkMode ? const Color(0xFFFFC857) : const Color(0xFFB87908),
      ),
      RequestStatus.approved => (
        label: appText(context, 'อนุมัติแล้ว', 'Approved'),
        color: _darkMode ? const Color(0xFF55D6A5) : _green,
      ),
      RequestStatus.rejected => (
        label: appText(context, 'ไม่อนุมัติ', 'Rejected'),
        color: _darkMode ? const Color(0xFFFF7777) : const Color(0xFFD45151),
      ),
      RequestStatus.paid => (
        label: appText(context, 'จ่ายเงินแล้ว', 'Paid'),
        color: _darkMode ? const Color(0xFF75B7FF) : const Color(0xFF3975C6),
      ),
    };
  }
}

class NewRequestDialog extends StatefulWidget {
  const NewRequestDialog({super.key, required this.workflow});

  final DeptClaimWorkflowService workflow;

  @override
  State<NewRequestDialog> createState() => _NewRequestDialogState();
}

class _NewRequestDialogState extends State<NewRequestDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '1');
  final _nameController = TextEditingController();
  final _unitController = TextEditingController(text: 'รายการ');
  final _priceController = TextEditingController(text: '0');
  final _noteController = TextEditingController();
  List<MaterialOption> _materials = [];
  String? _selectedMaterialId;
  String? _loadError;
  bool _isLoading = true;
  MaterialOption? get _selectedMaterial {
    for (final material in _materials) {
      if ('${material.id}' == _selectedMaterialId) return material;
    }
    return null;
  }

  bool get _isCustomOther =>
      _selectedMaterial?.name == 'วัสดุอื่นๆ (ระบุรายละเอียด)';

  @override
  void initState() {
    super.initState();
    unawaited(_loadMaterials());
  }

  Future<void> _loadMaterials() async {
    try {
      final materials = await widget.workflow.materials();
      if (!mounted) return;
      setState(() {
        _materials = materials;
        _isLoading = false;
        _loadError = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = '$error';
      });
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _nameController.dispose();
    _unitController.dispose();
    _priceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final material = _selectedMaterial;
    if (material == null) return;
    final itemName = _isCustomOther
        ? _nameController.text.trim()
        : material.name;
    Navigator.pop(context, (
      item: itemName,
      category: material.category,
      quantity: int.parse(_quantityController.text),
      unit: _isCustomOther ? _unitController.text.trim() : material.unit,
      materialId: _isCustomOther ? null : material.id,
      price: _isCustomOther ? double.parse(_priceController.text) : null,
      note: _noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final compactLayout = MediaQuery.sizeOf(context).width < 520;

    Widget unitField() {
      return TextFormField(
        key: const ValueKey('other-item-unit'),
        controller: _unitController,
        decoration: InputDecoration(
          labelText: appText(context, 'หน่วย', 'Unit'),
          prefixIcon: const Icon(Icons.straighten_rounded, size: 20),
          border: const OutlineInputBorder(),
        ),
        validator: (value) => (value ?? '').trim().isEmpty
            ? appText(context, 'กรุณาระบุหน่วย', 'Enter a unit.')
            : null,
      );
    }

    Widget priceField() {
      return TextFormField(
        key: const ValueKey('other-item-price'),
        controller: _priceController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: appText(context, 'ราคาต่อหน่วย', 'Unit price'),
          prefixIcon: const Icon(Icons.payments_outlined, size: 20),
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          final price = double.tryParse(value ?? '');
          return price == null || price < 0
              ? appText(context, 'ระบุราคาที่ถูกต้อง', 'Enter a valid price.')
              : null;
        },
      );
    }

    return AlertDialog(
      scrollable: true,
      backgroundColor: _surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
      actionsPadding: const EdgeInsets.fromLTRB(20, 2, 20, 18),
      title: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _darkMode
                  ? const Color(0xFF1D4038)
                  : const Color(0xFFEAF5F0),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.post_add_rounded, color: _green, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'สร้างรายการเบิก', 'New request'),
                  style: TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  appText(
                    context,
                    'กรอกรายละเอียดวัสดุที่ต้องการเบิก',
                    'Enter the item details for your request',
                  ),
                  style: TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 17, color: _green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      appText(context, 'รายการวัสดุ', 'Item details'),
                      style: TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loadError != null)
                Text(
                  _loadError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              else if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _selectedMaterialId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: appText(context, 'เลือกวัสดุ', 'Select item'),
                    prefixIcon: const Icon(Icons.category_outlined, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final material in _materials)
                      DropdownMenuItem(
                        value: '${material.id}',
                        child: Text(
                          '${material.name} · ${material.category}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedMaterialId = value;
                      final material = _selectedMaterial;
                      if (material != null) {
                        _nameController.text = material.name;
                        _unitController.text = material.unit;
                        _priceController.text = material.price.toStringAsFixed(
                          2,
                        );
                      }
                    });
                  },
                  validator: (value) => value == null
                      ? appText(context, 'กรุณาเลือกวัสดุ', 'Select an item.')
                      : null,
                ),
              if (_isCustomOther) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('other-item-name'),
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: appText(context, 'ชื่อวัสดุอื่นๆ', 'Item name'),
                    prefixIcon: const Icon(Icons.edit_outlined, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? appText(
                          context,
                          'กรุณาระบุชื่อวัสดุ',
                          'Enter an item name.',
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                if (compactLayout)
                  Column(
                    children: [
                      unitField(),
                      const SizedBox(height: 12),
                      priceField(),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(child: unitField()),
                      const SizedBox(width: 12),
                      Expanded(child: priceField()),
                    ],
                  ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 17, color: _green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      appText(
                        context,
                        'จำนวนและรายละเอียด',
                        'Quantity & notes',
                      ),
                      style: TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: appText(context, 'จำนวนที่ต้องการ', 'Quantity'),
                  prefixIcon: const Icon(Icons.numbers_rounded, size: 20),
                  border: const OutlineInputBorder(),
                  suffixText: _isCustomOther
                      ? _unitController.text
                      : _selectedMaterial?.unit ??
                            appText(context, 'หน่วย', 'units'),
                ),
                validator: (value) {
                  final quantity = int.tryParse(value ?? '');
                  if (quantity == null || quantity < 1) {
                    return appText(
                      context,
                      'กรุณาระบุจำนวนตั้งแต่ 1 ขึ้นไป',
                      'Enter a quantity of at least 1.',
                    );
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: appText(
                    context,
                    'หมายเหตุ (ถ้ามี)',
                    'Notes (optional)',
                  ),
                  hintText: appText(
                    context,
                    'ระบุวัตถุประสงค์การใช้งาน',
                    'Describe the purpose of this request.',
                  ),
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 42),
                    child: Icon(Icons.notes_rounded, size: 20),
                  ),
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: _muted,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(appText(context, 'ยกเลิก', 'Cancel')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _isLoading || _loadError != null ? null : _submit,
                icon: const Icon(Icons.send_rounded, size: 17),
                label: Text(appText(context, 'ส่งคำขอ', 'Submit request')),
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({this.compact = false, this.iconOnly = false});

  final bool compact;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: _darkMode
                ? const Color(0xFF2C493F)
                : const Color(0xFFE8F4EE),
            borderRadius: BorderRadius.circular(15),
            boxShadow: [
              BoxShadow(
                color: _green.withValues(alpha: 0.10),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/icon/Designer.png',
              key: const ValueKey('brand-logo'),
              width: compact ? 35 : 40,
              height: compact ? 35 : 40,
              fit: BoxFit.cover,
              semanticLabel: 'DeptClaim logo',
            ),
          ),
        ),
        if (!iconOnly) ...[
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'DeptClaim',
                style: TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              if (!compact)
                Text(
                  appText(
                    context,
                    'ระบบเบิกวัสดุแผนกวิชา',
                    'Department supplies claims',
                  ),
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.name,
    required this.imageUrl,
    required this.radius,
  });

  final String name;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final url = imageUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: _avatarSurface,
      child: url == null
          ? Text(
              name.isEmpty ? '?' : name.characters.first,
              style: TextStyle(
                color: _green,
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w700,
              ),
            )
          : ClipOval(
              child: Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Center(
                  child: Text(
                    name.isEmpty ? '?' : name.characters.first,
                    style: TextStyle(color: _green, fontSize: radius * 0.9),
                  ),
                ),
              ),
            ),
    );
  }
}

class NotificationPanel extends StatelessWidget {
  const NotificationPanel({
    super.key,
    required this.notifications,
    required this.onSelected,
    this.error,
  });

  final List<DeptClaimNotification> notifications;
  final ValueChanged<DeptClaimNotification> onSelected;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final unreadCount = notifications
        .where((notification) => notification.readAt == null)
        .length;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      unreadCount > 0
                          ? appText(
                              context,
                              'การแจ้งเตือน ($unreadCount ใหม่)',
                              'Notifications ($unreadCount new)',
                            )
                          : appText(context, 'การแจ้งเตือน', 'Notifications'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: appText(context, 'ปิด', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    )
                  : notifications.isEmpty
                  ? Center(
                      child: Text(
                        appText(
                          context,
                          'ยังไม่มีการแจ้งเตือน',
                          'No notifications yet.',
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: notifications.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final notification = notifications[index];
                        final createdAt = notification.createdAt;
                        final timestamp =
                            '${createdAt.day}/${createdAt.month}/${createdAt.year} '
                            '${createdAt.hour.toString().padLeft(2, '0')}:'
                            '${createdAt.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          leading: Icon(
                            notification.eventType == 'request_submitted'
                                ? Icons.assignment_add
                                : Icons.assignment_turned_in_outlined,
                            color: notification.readAt == null
                                ? _green
                                : _muted,
                          ),
                          title: Text(
                            switch (notification.eventType) {
                              'request_submitted' => appText(
                                context,
                                'มีคำขอเบิกใหม่',
                                'New material request',
                              ),
                              'request_approved' => appText(
                                context,
                                'คำขอได้รับการอนุมัติ',
                                'Request approved',
                              ),
                              'request_rejected' => appText(
                                context,
                                'คำขอไม่ได้รับการอนุมัติ',
                                'Request rejected',
                              ),
                              'request_paid' => appText(
                                context,
                                'ดำเนินการจ่ายเงินแล้ว',
                                'Request paid',
                              ),
                              'request_ready_for_payment' => appText(
                                context,
                                'มีคำขอรอจ่ายเงิน',
                                'Request ready for payment',
                              ),
                              _ => notification.title,
                            },
                            style: TextStyle(
                              fontWeight: notification.readAt == null
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          subtitle: Text('${notification.body}\n$timestamp'),
                          isThreeLine: true,
                          trailing: notification.readAt == null
                              ? const Icon(Icons.circle, size: 9, color: _green)
                              : null,
                          onTap: () => onSelected(notification),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.title,
    required this.value,
    required this.note,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String title;
  final String value;
  final String note;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _surface,
            _darkMode
                ? background.withValues(alpha: 0.12)
                : background.withValues(alpha: 0.52),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.15)),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: _darkMode ? 0.05 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _darkMode
                      ? background.withValues(alpha: 0.22)
                      : background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: _ink,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontSize: 9),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TableLabel extends StatelessWidget {
  const _TableLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(color: _muted, fontSize: 10, fontWeight: FontWeight.w600),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
