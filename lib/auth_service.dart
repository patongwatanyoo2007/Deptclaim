import 'dart:async';
import 'dart:convert';

import 'package:image_picker/image_picker.dart';

import 'backend_api.dart';

class DeptClaimDepartment {
  const DeptClaimDepartment({
    required this.id,
    required this.code,
    required this.name,
  });

  final String id;
  final String code;
  final String name;
}

class DeptClaimAccount {
  const DeptClaimAccount({
    required this.id,
    required this.email,
    required this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String email;
  final String displayName;
  final String? avatarUrl;
}

abstract interface class DeptClaimAuthService {
  DeptClaimAccount? get currentAccount;

  Stream<DeptClaimAccount?> get accountChanges;

  Future<List<DeptClaimDepartment>> departments();

  Future<DeptClaimAccount?> signIn({
    required String username,
    required String password,
  });

  Future<DeptClaimAccount?> signUp({
    required String username,
    required String displayName,
    required String email,
    required String password,
    required String departmentId,
    XFile? avatar,
  });

  Future<String> updateAvatar(XFile image);

  Future<void> updateDisplayName(String displayName);

  Future<void> updatePassword(String password);

  Future<void> deleteAccount();

  Future<void> signOut();
}

class BackendAuthService implements DeptClaimAuthService {
  BackendAuthService(this._api);

  final DeptClaimApiClient _api;
  final _accountChanges = StreamController<DeptClaimAccount?>.broadcast(
    sync: true,
  );
  DeptClaimAccount? _account;

  @override
  DeptClaimAccount? get currentAccount => _account;

  @override
  Stream<DeptClaimAccount?> get accountChanges => _accountChanges.stream;

  Future<void> restoreSession() async {
    final accountJson = _api.preferences.getString(
      DeptClaimApiClient.accountKey,
    );
    if (_api.token == null || accountJson == null) return;
    late final DeptClaimAccount cachedAccount;
    try {
      cachedAccount = _accountFromMap(jsonDecode(accountJson));
    } on FormatException {
      await _clearSession();
      return;
    }

    try {
      final response = await _api.get('/auth/me');
      final data = response['data'];
      if (data is! Map<String, dynamic>) {
        throw const DeptClaimApiException('เซิร์ฟเวอร์ไม่ได้ส่งบัญชีกลับมา');
      }
      final account = _accountFromMap(data);
      _setAccount(account);
      await _saveStoredAccount(account);
    } on DeptClaimApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _clearSession();
        _setAccount(null);
      } else {
        _setAccount(cachedAccount);
      }
    }
  }

  @override
  Future<List<DeptClaimDepartment>> departments() async {
    final response = await _api.get('/departments/public');
    final rows = response['data'];
    if (rows is! List) {
      throw const DeptClaimApiException('รูปแบบรายชื่อแผนกไม่ถูกต้อง');
    }
    return rows
        .map((row) {
          if (row is! Map<String, dynamic>) {
            throw const DeptClaimApiException(
              'ข้อมูลแผนกจากเซิร์ฟเวอร์ไม่ถูกต้อง',
            );
          }
          return DeptClaimDepartment(
            id: '${row['id']}',
            code: row['code'] as String,
            name: row['name'] as String,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<DeptClaimAccount?> signIn({
    required String username,
    required String password,
  }) async {
    final response = await _api.post(
      '/auth/login',
      body: {'username': username.trim(), 'password': password},
    );
    final token = response['token'];
    final user = response['user'];
    if (token is! String || token.isEmpty || user is! Map<String, dynamic>) {
      throw const DeptClaimApiException(
        'เซิร์ฟเวอร์ส่งข้อมูลเข้าสู่ระบบไม่ครบ',
      );
    }
    // Login is followed by local account persistence through the shared client.
    await _saveSession(token, user);
    final account = _accountFromMap(user);
    _setAccount(account);
    return account;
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
    await _api.post(
      '/auth/register',
      body: {
        'username': username.trim(),
        'name': displayName.trim(),
        'email': email.trim(),
        'password': password,
        'departmentId': int.tryParse(departmentId),
      },
    );
    final account = await signIn(username: username, password: password);
    if (avatar != null) await updateAvatar(avatar);
    return account;
  }

  @override
  Future<String> updateAvatar(XFile image) async {
    if (_account == null) {
      throw const DeptClaimApiException('กรุณาเข้าสู่ระบบก่อนอัปโหลดรูป');
    }
    final response = await _api.putBytes(
      '/auth/me/avatar',
      bytes: await image.readAsBytes(),
      contentType: _contentType(image.mimeType),
    );
    final data = response['data'];
    if (data is! Map<String, dynamic> || data['avatarUrl'] is! String) {
      throw const DeptClaimApiException('เซิร์ฟเวอร์ไม่ได้ส่ง URL รูปกลับมา');
    }
    final avatarUrl = _api.absoluteUrl(data['avatarUrl'] as String);
    _setAccount(
      DeptClaimAccount(
        id: _account!.id,
        email: _account!.email,
        displayName: _account!.displayName,
        avatarUrl: avatarUrl,
      ),
    );
    await _saveStoredAccount(_account!);
    return avatarUrl;
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    final response = await _api.patch(
      '/auth/me',
      body: {'name': displayName.trim()},
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const DeptClaimApiException(
        'เซิร์ฟเวอร์ไม่ได้ส่งข้อมูลบัญชีกลับมา',
      );
    }
    _setAccount(_accountFromMap(data));
    await _saveStoredAccount(_account!);
  }

  @override
  Future<void> updatePassword(String password) async {
    await _api.patch('/auth/me/password', body: {'password': password});
  }

  @override
  Future<void> deleteAccount() async {
    await _api.delete('/auth/me');
    await signOut();
  }

  @override
  Future<void> signOut() async {
    await _clearSession();
    _setAccount(null);
  }

  String _contentType(String? mimeType) => switch (mimeType) {
    'image/png' => 'image/png',
    'image/webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  DeptClaimAccount _accountFromMap(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] == null ||
        value['email'] is! String ||
        value['name'] is! String) {
      throw const FormatException('Invalid account data');
    }
    final avatar = value['avatarUrl'];
    return DeptClaimAccount(
      id: '${value['id']}',
      email: value['email'] as String,
      displayName: value['name'] as String,
      avatarUrl: avatar is String && avatar.isNotEmpty
          ? _api.absoluteUrl(avatar)
          : null,
    );
  }

  void _setAccount(DeptClaimAccount? account) {
    _account = account;
    _accountChanges.add(account);
  }

  Future<void> _saveSession(String token, Map<String, dynamic> user) async {
    // The token is stored by the API client's shared preferences.
    await _api.preferences.setString(DeptClaimApiClient.tokenKey, token);
    await _api.preferences.setString(
      DeptClaimApiClient.accountKey,
      jsonEncode(user),
    );
  }

  Future<void> _saveStoredAccount(DeptClaimAccount account) async {
    await _api.preferences.setString(
      DeptClaimApiClient.accountKey,
      jsonEncode({
        'id': account.id,
        'email': account.email,
        'name': account.displayName,
        'avatarUrl': account.avatarUrl,
      }),
    );
  }

  Future<void> _clearSession() async {
    await _api.preferences.remove(DeptClaimApiClient.tokenKey);
    await _api.preferences.remove(DeptClaimApiClient.accountKey);
  }
}
