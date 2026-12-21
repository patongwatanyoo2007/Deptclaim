import 'dart:async';
import 'dart:convert';

import 'package:dept_claim/auth_service.dart';
import 'package:dept_claim/backend_api.dart';
import 'package:dept_claim/workflow_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('signs in against backend and restores the persisted session', () async {
    final preferences = await SharedPreferences.getInstance();
    final client = DeptClaimApiClient(
      baseUrl: 'http://localhost:3000/api',
      preferences: preferences,
      client: MockClient((request) async {
        if (request.method == 'POST') {
          expect(request.url.path, '/api/auth/login');
          expect(jsonDecode(request.body), {
            'username': 'staff',
            'password': 'password123',
          });
          return _jsonResponse({
            'token': 'backend-jwt',
            'user': {
              'id': 7,
              'email': 'staff@example.com',
              'name': 'สมชาย',
              'avatarUrl': null,
            },
          });
        }

        expect(request.method, 'GET');
        expect(request.url.path, '/api/auth/me');
        expect(request.headers['Authorization'], 'Bearer backend-jwt');
        return _jsonResponse({
          'data': {
            'id': 7,
            'email': 'staff@example.com',
            'name': 'สมชาย ใจดี',
            'avatarUrl': null,
          },
        });
      }),
    );
    final auth = BackendAuthService(client);

    final account = await auth.signIn(
      username: 'staff',
      password: 'password123',
    );

    expect(account?.id, '7');
    expect(client.token, 'backend-jwt');

    final restored = BackendAuthService(client);
    await restored.restoreSession();
    expect(restored.currentAccount?.email, 'staff@example.com');
  });

  test(
    'surfaces backend errors instead of treating them as successful data',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final client = DeptClaimApiClient(
        baseUrl: 'http://localhost:3000/api',
        preferences: preferences,
        client: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(jsonEncode({'message': 'บัญชีถูกปิดใช้งาน'})),
            403,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );

      await expectLater(
        client.get('/auth/me'),
        throwsA(
          isA<DeptClaimApiException>()
              .having((error) => error.message, 'message', 'บัญชีถูกปิดใช้งาน')
              .having((error) => error.statusCode, 'statusCode', 403),
        ),
      );
    },
  );

  test(
    'refreshes MySQL-backed requests when a realtime signal arrives',
    () async {
      final preferences = await SharedPreferences.getInstance();
      var requestCount = 0;
      final api = DeptClaimApiClient(
        baseUrl: 'http://localhost:3000/api',
        preferences: preferences,
        client: MockClient((request) async {
          expect(request.url.path, '/api/requests');
          requestCount++;
          return _jsonResponse({'data': []});
        }),
      );
      final realtime = StreamController<void>.broadcast();
      final workflow = BackendWorkflowService(
        api,
        realtimeRefreshes: realtime.stream,
      );
      final firstLoad = Completer<void>();
      final realtimeLoad = Completer<void>();
      final subscription = workflow.requests().listen((requests) {
        expect(requests, isEmpty);
        if (requestCount == 1) firstLoad.complete();
        if (requestCount == 2) realtimeLoad.complete();
      });

      await firstLoad.future.timeout(const Duration(seconds: 2));
      realtime.add(null);
      await realtimeLoad.future.timeout(const Duration(seconds: 2));

      expect(requestCount, 2);
      await subscription.cancel();
      await realtime.close();
    },
  );
}

http.Response _jsonResponse(Map<String, dynamic> body) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}
