import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseRealtimeBridge {
  SupabaseRealtimeBridge(SupabaseClient client) {
    _channel = client
        .channel('deptclaim:refresh')
        .onBroadcast(
          event: 'refresh',
          callback: (_) {
            if (!_refreshes.isClosed) _refreshes.add(null);
          },
        )
        .subscribe((status, error) {
          if (status.name == 'channelError' || status.name == 'timedOut') {
            debugPrint('Supabase Realtime subscription failed: $error');
          }
        });
  }

  final StreamController<void> _refreshes = StreamController<void>.broadcast();
  late final RealtimeChannel _channel;

  Stream<void> get refreshes => _refreshes.stream;

  Future<void> dispose() async {
    await _channel.unsubscribe();
    await _refreshes.close();
  }
}
