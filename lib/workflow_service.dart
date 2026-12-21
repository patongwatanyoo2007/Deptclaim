import 'dart:async';

import 'backend_api.dart';

enum RequestStatus { pending, approved, rejected, paid }

typedef RequestDraft = ({
  String item,
  String category,
  int quantity,
  String unit,
  int? materialId,
  double? price,
  String note,
});

class MaterialOption {
  const MaterialOption({
    required this.id,
    required this.name,
    required this.category,
    required this.unit,
    required this.price,
  });

  final int id;
  final String name;
  final String category;
  final String unit;
  final double price;

  factory MaterialOption.fromRow(Map<String, dynamic> row) {
    return MaterialOption(
      id: _asInt(row['id'], 'material id'),
      name: row['name'] as String,
      category: row['category'] as String,
      unit: row['unit'] as String,
      price: _asDouble(row['stdPrice'], 'material price'),
    );
  }
}

class MaterialRequest {
  const MaterialRequest({
    required this.id,
    required this.code,
    required this.item,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.requester,
    required this.date,
    required this.status,
    this.total = 0,
  });

  final String id;
  final String code;
  final String item;
  final String category;
  final int quantity;
  final String unit;
  final String requester;
  final String date;
  final RequestStatus status;
  final double total;

  factory MaterialRequest.fromBackendRow(Map<String, dynamic> row) {
    final id = '${row['id']}';
    final createdAt = DateTime.parse(row['createdAt'] as String).toLocal();
    final rawItems = row['items'];
    final items = rawItems is List
        ? rawItems.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];
    final firstItem = items.isEmpty ? const <String, dynamic>{} : items.first;
    final requester = row['requester'];
    final status = switch (row['status']) {
      'pending' => RequestStatus.pending,
      'approved' => RequestStatus.approved,
      'rejected' => RequestStatus.rejected,
      'paid' => RequestStatus.paid,
      final value => throw FormatException('Unknown request status: $value'),
    };
    const months = [
      'ม.ค.',
      'ก.พ.',
      'มี.ค.',
      'เม.ย.',
      'พ.ค.',
      'มิ.ย.',
      'ก.ค.',
      'ส.ค.',
      'ก.ย.',
      'ต.ค.',
      'พ.ย.',
      'ธ.ค.',
    ];

    return MaterialRequest(
      id: id,
      code: 'REQ-${id.padLeft(4, '0')}',
      item: firstItem['name'] as String? ?? row['title'] as String,
      category: firstItem['category'] as String? ?? 'อื่นๆ',
      quantity: _asIntOr(firstItem['qty'], 1),
      unit: firstItem['unit'] as String? ?? 'รายการ',
      requester: requester is Map<String, dynamic>
          ? requester['name'] as String? ?? '-'
          : '-',
      date:
          '${createdAt.day} ${months[createdAt.month - 1]} '
          '${createdAt.year + 543}',
      status: status,
      total: row['total'] == null
          ? 0
          : _asDouble(row['total'], 'request total'),
    );
  }
}

class DeptClaimNotification {
  const DeptClaimNotification({
    required this.id,
    required this.eventType,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.readAt,
    this.requestId,
  });

  final String id;
  final String eventType;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? requestId;

  factory DeptClaimNotification.fromBackendRow(Map<String, dynamic> row) {
    final readAt = row['readAt'];
    return DeptClaimNotification(
      id: '${row['id']}',
      eventType: row['eventType'] as String,
      title: row['title'] as String,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['createdAt'] as String).toLocal(),
      readAt: readAt == null
          ? null
          : DateTime.parse(readAt as String).toLocal(),
      requestId: row['requestId'] == null ? null : '${row['requestId']}',
    );
  }
}

abstract interface class DeptClaimWorkflowService {
  Future<String> currentRole();

  Stream<List<MaterialRequest>> requests();

  Stream<List<DeptClaimNotification>> notifications();

  Future<List<MaterialOption>> materials();

  Future<MaterialRequest> createRequest({
    required String item,
    required String category,
    required int quantity,
    required String unit,
    int? materialId,
    double? price,
    String note = '',
  });

  Future<void> updateRequestStatus(String requestId, RequestStatus status);

  Future<void> markNotificationRead(String notificationId);
}

class BackendWorkflowService implements DeptClaimWorkflowService {
  BackendWorkflowService(this._api, {Stream<void>? realtimeRefreshes})
    : _realtimeRefreshes = realtimeRefreshes;

  final DeptClaimApiClient _api;
  final Stream<void>? _realtimeRefreshes;

  @override
  Future<String> currentRole() async {
    final response = await _api.get('/auth/me');
    final data = response['data'];
    if (data is! Map<String, dynamic> || data['role'] is! String) {
      throw const DeptClaimApiException(
        'เซิร์ฟเวอร์ไม่ได้ส่งสิทธิ์ผู้ใช้กลับมา',
      );
    }
    return data['role'] as String;
  }

  @override
  Stream<List<MaterialRequest>> requests() => _poll(() async {
    final response = await _api.get('/requests');
    return _parseRows(
      response['data'],
      MaterialRequest.fromBackendRow,
      'รายการเบิก',
    );
  });

  @override
  Stream<List<DeptClaimNotification>> notifications() => _poll(() async {
    final response = await _api.get('/notifications');
    return _parseRows(
      response['data'],
      DeptClaimNotification.fromBackendRow,
      'การแจ้งเตือน',
    );
  });

  @override
  Future<List<MaterialOption>> materials() async {
    final response = await _api.get('/materials');
    return _parseRows(response['data'], MaterialOption.fromRow, 'รายการวัสดุ');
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
    final itemData = <String, dynamic>{
      'name': item,
      'category': category,
      'qty': quantity,
      'unit': unit,
      if (materialId != null) 'materialId': materialId,
      if (materialId == null && price != null) 'price': price,
    };
    final response = await _api.post(
      '/requests',
      body: {
        'title': item,
        'note': note,
        'items': [itemData],
      },
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const DeptClaimApiException('เซิร์ฟเวอร์ไม่ได้ส่งคำขอกลับมา');
    }
    return MaterialRequest.fromBackendRow(data);
  }

  @override
  Future<void> updateRequestStatus(
    String requestId,
    RequestStatus status,
  ) async {
    if (status == RequestStatus.approved || status == RequestStatus.rejected) {
      await _api.patch(
        '/requests/$requestId/review',
        body: {
          'action': status == RequestStatus.approved ? 'approve' : 'reject',
        },
      );
    } else if (status == RequestStatus.paid) {
      await _api.patch('/requests/$requestId/pay');
    }
  }

  @override
  Future<void> markNotificationRead(String notificationId) async {
    await _api.patch('/notifications/$notificationId/read');
  }

  Stream<List<T>> _poll<T>(Future<List<T>> Function() load) {
    return Stream.multi((controller) {
      var isCancelled = false;
      var isLoading = false;
      Future<void> refresh() async {
        if (isCancelled || isLoading) return;
        isLoading = true;
        try {
          final values = await load();
          if (!isCancelled) controller.add(values);
        } on Exception catch (error, stackTrace) {
          controller.addError(error, stackTrace);
        } finally {
          isLoading = false;
        }
      }

      unawaited(refresh());
      final timer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(refresh()),
      );
      final realtimeSubscription = _realtimeRefreshes?.listen(
        (_) => unawaited(refresh()),
      );
      controller.onCancel = () {
        isCancelled = true;
        timer.cancel();
        unawaited(realtimeSubscription?.cancel());
      };
    });
  }

  List<T> _parseRows<T>(
    Object? value,
    T Function(Map<String, dynamic>) parse,
    String label,
  ) {
    if (value is! List) {
      throw DeptClaimApiException('รูปแบบข้อมูล$labelไม่ถูกต้อง');
    }
    return value
        .map((row) {
          if (row is! Map<String, dynamic>) {
            throw DeptClaimApiException('ข้อมูล$labelจากเซิร์ฟเวอร์ไม่ถูกต้อง');
          }
          return parse(row);
        })
        .toList(growable: false);
  }
}

int _asInt(Object? value, String field) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  if (parsed == null) throw FormatException('Invalid $field');
  return parsed;
}

int _asIntOr(Object? value, int fallback) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  return parsed ?? fallback;
}

double _asDouble(Object? value, String field) {
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  if (parsed == null) throw FormatException('Invalid $field');
  return parsed;
}
