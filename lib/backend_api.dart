import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class DeptClaimApiException implements Exception {
  const DeptClaimApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class DeptClaimApiClient {
  DeptClaimApiClient({
    required String baseUrl,
    required SharedPreferences preferences,
    http.Client? client,
  }) : _baseUri = Uri.parse(
         baseUrl.endsWith('/') ? baseUrl : '$baseUrl/',
       ),
       _preferences = preferences,
       _client = client ?? http.Client();

  static const tokenKey = 'deptclaim_token';
  static const accountKey = 'deptclaim_account';

  final Uri _baseUri;
  final SharedPreferences _preferences;
  final http.Client _client;

  SharedPreferences get preferences => _preferences;

  String? get token => _preferences.getString(tokenKey);

  String absoluteUrl(String path) {
    final serverRoot = _baseUri.replace(path: '', query: null, fragment: null);
    return serverRoot.resolve(path).toString();
  }

  Uri _apiUri(String path) =>
      _baseUri.resolve(path.startsWith('/') ? path.substring(1) : path);

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
  }) => _send('POST', path, body: body);

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
  }) => _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> putBytes(
    String path, {
    required List<int> bytes,
    required String contentType,
  }) async {
    final request = http.Request('PUT', _apiUri(path))
      ..headers['Content-Type'] = contentType
      ..bodyBytes = bytes;
    return _dispatch(request);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, _apiUri(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _dispatch(request);
  }

  Future<Map<String, dynamic>> _dispatch(http.Request request) async {
    request.headers['Accept'] = 'application/json';
    final currentToken = token;
    if (currentToken != null && currentToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $currentToken';
    }

    try {
      final streamed = await _client.send(request).timeout(
        const Duration(seconds: 20),
      );
      final response = await http.Response.fromStream(streamed);
      final text = utf8.decode(response.bodyBytes);
      final Object? decoded;
      try {
        decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
      } on FormatException {
        throw DeptClaimApiException(
          'เซิร์ฟเวอร์ตอบกลับไม่ใช่ JSON (HTTP ${response.statusCode})',
          statusCode: response.statusCode,
        );
      }

      if (decoded is! Map<String, dynamic>) {
        throw DeptClaimApiException(
          'รูปแบบข้อมูลจากเซิร์ฟเวอร์ไม่ถูกต้อง',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DeptClaimApiException(
          decoded['message'] is String
              ? decoded['message'] as String
              : 'คำขอไม่สำเร็จ (HTTP ${response.statusCode})',
          statusCode: response.statusCode,
        );
      }
      return decoded;
    } on DeptClaimApiException {
      rethrow;
    } on TimeoutException {
      throw const DeptClaimApiException(
        'เซิร์ฟเวอร์ใช้เวลาตอบกลับนานเกินไป กรุณาลองอีกครั้ง',
        statusCode: 0,
      );
    } on http.ClientException catch (error) {
      throw DeptClaimApiException(
        'เชื่อมต่อ DeptClaim API ไม่สำเร็จ: ${error.message}',
        statusCode: 0,
      );
    }
  }
}
