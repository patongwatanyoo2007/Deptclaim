import 'dart:async';

import 'package:dept_claim/main.dart';
import 'package:dept_claim/auth_service.dart';
import 'package:dept_claim/backend_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dept_claim/workflow_service.dart';

class _FakeAuthService implements DeptClaimAuthService {
  _FakeAuthService({this._account, this.departmentError});

  DeptClaimAccount? _account;
  final Object? departmentError;
  String? signedInUsername;
  String? signedUpUsername;
  final _accountChanges = StreamController<DeptClaimAccount?>.broadcast(
    sync: true,
  );

  @override
  DeptClaimAccount? get currentAccount => _account;

  @override
  Stream<DeptClaimAccount?> get accountChanges => _accountChanges.stream;

  @override
  Future<List<DeptClaimDepartment>> departments() async {
    if (departmentError != null) throw departmentError!;
    return const [
      DeptClaimDepartment(id: 'dept-it', code: 'IT', name: 'เทคโนโลยีสารสนเทศ'),
    ];
  }

  @override
  Future<DeptClaimAccount?> signIn({
    required String username,
    required String password,
  }) async {
    signedInUsername = username;
    _account = DeptClaimAccount(
      id: 'test-user',
      email: username.contains('@') ? username : '$username@example.com',
      displayName: 'ผู้ใช้ทดสอบ',
    );
    _accountChanges.add(_account);
    return _account;
  }

  @override
  Future<DeptClaimAccount?> signUp({
    required String username,
    required String displayName,
    required String email,
    required String password,
    required String departmentId,
    XFile? avatar,
  }) async {
    signedUpUsername = username;
    _account = DeptClaimAccount(
      id: 'test-user',
      email: email,
      displayName: displayName,
    );
    _accountChanges.add(_account);
    return _account;
  }

  @override
  Future<String> updateAvatar(XFile image) async =>
      'https://example.com/avatar';

  @override
  Future<void> updateDisplayName(String displayName) async {
    _account = DeptClaimAccount(
      id: _account!.id,
      email: _account!.email,
      displayName: displayName,
      avatarUrl: _account!.avatarUrl,
    );
    _accountChanges.add(_account);
  }

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> deleteAccount() => signOut();

  @override
  Future<void> signOut() async {
    _account = null;
    _accountChanges.add(null);
  }

  Future<void> dispose() => _accountChanges.close();
}

class _FakeWorkflowService implements DeptClaimWorkflowService {
  _FakeWorkflowService({this.error});

  final Object? error;
  RequestDraft? createdDraft;

  @override
  Future<String> currentRole() async {
    if (error != null) throw error!;
    return 'staff';
  }

  @override
  Stream<List<MaterialRequest>> requests() {
    if (error != null) return Stream.error(error!);
    return Stream.value([
      const MaterialRequest(
        id: 'request-248',
        code: 'REQ-0248',
        item: 'กระดาษ A4 80 แกรม',
        category: 'วัสดุสำนักงาน',
        quantity: 5,
        unit: 'รีม',
        requester: 'อ. พิมพ์ชนก ใจดี',
        date: '15 ธ.ค. 2569',
        status: RequestStatus.pending,
        total: 250,
      ),
    ]);
  }

  @override
  Stream<List<DeptClaimNotification>> notifications() =>
      error == null ? Stream.value([]) : Stream.error(error!);

  @override
  Future<List<MaterialOption>> materials() async {
    if (error != null) throw error!;
    return const [
      MaterialOption(
        id: 1,
        name: 'กระดาษ A4 80 แกรม',
        category: 'วัสดุสำนักงาน',
        unit: 'รีม',
        price: 120,
      ),
      MaterialOption(
        id: 6,
        name: 'วัสดุอื่นๆ (ระบุรายละเอียด)',
        category: 'อื่นๆ',
        unit: 'รายการ',
        price: 0,
      ),
    ];
  }

  @override
  Future<MaterialRequest> createRequest({
    required String item,
    required String category,
    required int quantity,
    required String unit,
    int? materialId,
    double? price,
    String note = '',
  }) async {
    createdDraft = (
      item: item,
      category: category,
      quantity: quantity,
      unit: unit,
      materialId: materialId,
      price: price,
      note: note,
    );
    return MaterialRequest(
      id: 'new-request',
      code: 'REQ-0250',
      item: item,
      category: category,
      quantity: quantity,
      unit: unit,
      requester: 'ผู้ใช้ทดสอบ',
      date: '16 ธ.ค. 2569',
      status: RequestStatus.pending,
    );
  }

  @override
  Future<void> updateRequestStatus(
    String requestId,
    RequestStatus status,
  ) async {}

  @override
  Future<void> markNotificationRead(String notificationId) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('login screen shows the DeptClaim brand and logo', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    expect(find.text('DeptClaim'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-brand-logo')), findsOneWidget);
    expect(find.text('ยินดีต้อนรับกลับ'), findsOneWidget);
  });

  testWidgets('shows DeptClaim dashboard and recent material requests', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    expect(find.text('DeptClaim'), findsOneWidget);
    expect(find.byKey(const ValueKey('brand-logo')), findsOneWidget);
    expect(find.text('รายการเบิกล่าสุด'), findsOneWidget);
    expect(find.text('กระดาษ A4 80 แกรม'), findsOneWidget);
  });

  testWidgets('requests page shows only the recent requests panel', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('รายการเบิก'));
    await tester.pumpAndSettle();

    expect(find.text('รายการเบิกล่าสุด'), findsOneWidget);
    expect(find.text('รายการรออนุมัติ'), findsNothing);
    expect(find.text('อนุมัติแล้วเดือนนี้'), findsNothing);
    expect(find.text('วัสดุใกล้หมด'), findsNothing);
    expect(find.text('คำขอทั้งหมด'), findsNothing);
  });

  testWidgets('reports page shows status totals instead of dashboard content', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('รายงาน'));
    await tester.pumpAndSettle();

    expect(find.text('รายงานการเบิก'), findsOneWidget);
    expect(find.text('สัดส่วนคำขอตามสถานะ'), findsOneWidget);
    expect(find.text('รายการรออนุมัติ'), findsNothing);
    expect(find.text('รายการเบิกล่าสุด'), findsNothing);
    expect(find.text('250.00 บาท'), findsNWidgets(2));
  });

  testWidgets('expands mobile search inline and filters as you type', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.byKey(const ValueKey('request-search-field')), findsNothing);
    await tester.tap(find.byTooltip('ค้นหา'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.byKey(const ValueKey('request-search-field')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('request-search-field')),
      'not-found',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('ไม่พบรายการที่ค้นหา'), findsOneWidget);
  });

  testWidgets('switches between light and dark themes', (tester) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );

    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.light,
    );

    await tester.tap(find.byKey(const ValueKey('theme-toggle')));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.dark,
    );
    expect(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.getBool('dark_mode'),
      ),
      completion(isTrue),
    );
    expect(find.byTooltip('เปลี่ยนเป็นธีมสว่าง'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-toggle')));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.light,
    );
  });

  testWidgets('opens settings and switches the app language', (tester) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('การตั้งค่า'), findsOneWidget);

    await tester.ensureVisible(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('อังกฤษ').last);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.getString('app_language'),
      ),
      completion('en'),
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('confirms account deletion from settings', (tester) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('delete-account')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('settings-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยืนยันลบบัญชี'));
    await tester.pumpAndSettle();

    expect(find.text('ยินดีต้อนรับกลับ'), findsOneWidget);
  });

  testWidgets('shows backend API errors for failed request loads', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(
        auth: auth,
        workflow: _FakeWorkflowService(
          error: const DeptClaimApiException(
            'ไม่สามารถเชื่อมต่อ backend API ได้',
            statusCode: 0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('ไม่สามารถเชื่อมต่อ backend API ได้'),
      findsWidgets,
    );
  });

  testWidgets('creates an account and displays the profile photo option', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );

    await tester.tap(find.text('ยังไม่มีบัญชี? สมัครสมาชิก'));
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มรูปโปรไฟล์ (ไม่บังคับ)'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('เทคโนโลยีสารสนเทศ'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'ทดสอบ ผู้ใช้');
    await tester.enterText(fields.at(1), 'testuser');
    await tester.enterText(fields.at(2), 'test@example.com');
    await tester.enterText(fields.at(3), 'password123');
    await tester.enterText(fields.at(4), 'password123');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final submitButton = find.widgetWithText(FilledButton, 'สมัครสมาชิก');
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('บัญชีของฉัน'));
    await tester.pumpAndSettle();
    expect(find.text('ทดสอบ ผู้ใช้'), findsOneWidget);
    expect(find.text('test@example.com'), findsOneWidget);
    expect(auth.signedUpUsername, 'testuser');
  });

  testWidgets('explains how to fix department table permissions', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      departmentError: const DeptClaimApiException(
        'permission denied for table departments',
        statusCode: 403,
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );

    await tester.tap(find.text('ยังไม่มีบัญชี? สมัครสมาชิก'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('permission denied for table departments'),
      findsOneWidget,
    );
  });

  testWidgets('signs in with a username and password', (tester) async {
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );

    expect(find.text('ชื่อผู้ใช้'), findsOneWidget);
    expect(
      find.text('username : ใส่ชื่อผู้ใช้ที่สมัคร หรืออีเมลที่ใช้สมัคร'),
      findsOneWidget,
    );
    expect(
      find.text('password : ให้ใส่รหัสที่คุณลงทะเบียนไว้'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'testuser');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('เข้าสู่ระบบ'));
    await tester.pumpAndSettle();

    expect(find.text('รายการเบิกล่าสุด'), findsOneWidget);
    expect(auth.signedInUsername, 'testuser');
    await tester.tap(find.byTooltip('บัญชีของฉัน'));
    await tester.pumpAndSettle();
    expect(find.text('ผู้ใช้ทดสอบ'), findsOneWidget);
  });

  testWidgets('creates a new material request from the request form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      DeptClaimApp(auth: auth, workflow: _FakeWorkflowService()),
    );

    await tester.tap(find.text('เบิกใหม่'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกวัสดุ'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('กระดาษ A4 80 แกรม').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ส่งคำขอ'));
    await tester.pumpAndSettle();

    expect(find.textContaining('ส่งคำขอ REQ-'), findsOneWidget);
    expect(find.text('1 รีม'), findsOneWidget);
  });

  testWidgets('submits a custom item under the Other category', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = _FakeAuthService(
      account: const DeptClaimAccount(
        id: 'test-user',
        email: 'somchai@example.com',
        displayName: 'สมชาย ใจดี',
      ),
    );
    final workflow = _FakeWorkflowService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(DeptClaimApp(auth: auth, workflow: workflow));
    await tester.pumpAndSettle();

    await tester.tap(find.text('เบิกใหม่'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกวัสดุ'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('วัสดุอื่นๆ').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('other-item-name')),
      'หัวแปลง USB-C',
    );
    await tester.enterText(
      find.byKey(const ValueKey('other-item-unit')),
      'ชิ้น',
    );
    await tester.enterText(
      find.byKey(const ValueKey('other-item-price')),
      '85',
    );
    await tester.ensureVisible(find.text('ส่งคำขอ'));
    await tester.tap(find.text('ส่งคำขอ'));
    await tester.pumpAndSettle();

    expect(workflow.createdDraft?.item, 'หัวแปลง USB-C');
    expect(workflow.createdDraft?.category, 'อื่นๆ');
    expect(workflow.createdDraft?.materialId, isNull);
    expect(workflow.createdDraft?.price, 85);
  });

  testWidgets('shows unread notifications and opens the selected request', (
    tester,
  ) async {
    var selectedId = '';
    final notification = DeptClaimNotification(
      id: 'notification-1',
      eventType: 'request_approved',
      title: 'คำขอได้รับการอนุมัติ',
      body: 'REQ-0250 · กระดาษ A4',
      createdAt: DateTime.utc(2026, 12, 16, 10),
      readAt: null,
      requestId: 'request-1',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationPanel(
            notifications: [notification],
            onSelected: (value) => selectedId = value.id,
          ),
        ),
      ),
    );

    expect(find.text('Notifications (1 new)'), findsOneWidget);
    expect(find.text('Request approved'), findsOneWidget);
    await tester.tap(find.text('Request approved'));
    expect(selectedId, 'notification-1');
  });
}
