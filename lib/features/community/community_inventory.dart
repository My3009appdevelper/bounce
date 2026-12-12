import 'dart:math';
import '../../home_simulation.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/supabase_service.dart';
import 'community_service.dart';

/// A durable reservation is written before any remote mutation. Ambiguous
/// network failures keep the reservation until the same request is retried.
class CommunityInventory {
  CommunityInventory(this.home, this.persist);
  final HomeSimulation home;
  final Future<void> Function() persist;
  final _service = CommunityService();
  bool busy = false;
  Map<String, dynamic>? get reservation => home.progress.communityReservation;

  String _uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> _owner(Map<String, dynamic> r) async {
    await AuthService.ensureSession();
    if (SupabaseService.client.auth.currentUser?.id != r['user_id']) {
      throw StateError('Reservation belongs to another account');
    }
  }

  Future<void> start(
    String room,
    List<Map<String, dynamic>> balls,
    int hours,
  ) async {
    if (busy || reservation != null)
      throw StateError('Reservation already exists');
    busy = true;
    try {
      await AuthService.ensureSession();
      final available = <(String, int), int>{};
      for (final b in home.availableBalls()) {
        final key = (b.art.id, b.level);
        available[key] = (available[key] ?? 0) + 1;
      }
      for (final b in balls) {
        final key = (b['fruit_id'] as String, b['level'] as int);
        final q = b['quantity'] as int;
        if (q <= 0 || q > (available[key] ?? 0))
          throw StateError('Insufficient balls');
        available[key] = available[key]! - q;
      }
      if (balls.isEmpty || hours < 1 || hours > 24)
        throw StateError('Invalid selection');
      final r = <String, dynamic>{
        'room_id': room,
        'balls': balls,
        'hours': hours,
        'request_id': _uuid(),
        'user_id': SupabaseService.client.auth.currentUser!.id,
      };
      home.progress.communityReservation = r;
      await persist();
      await _submit(r);
    } finally {
      busy = false;
    }
  }

  Future<void> _submit(Map<String, dynamic> r) async {
    await _owner(r);
    final result = Map<String, dynamic>.from(
      await _service.loan(
            r['room_id'] as String,
            r['balls'] as List,
            r['hours'] as int,
            r['request_id'] as String,
          )
          as Map,
    );
    await _apply(r, result);
  }

  Future<void> _apply(Map<String, dynamic> r, Map<String, dynamic> loan) async {
    home.progress.communityReservation = loan['returned_at'] != null
        ? null
        : {...r, 'loan_id': loan['id'], 'return_at': loan['return_at']};
    await persist();
  }

  Future<void> reconcile({bool retryPending = false}) async {
    final r = reservation;
    if (r == null || busy) return;
    busy = true;
    try {
      await _owner(r);
      final state = await _service.playerState() as Map;
      for (final loan in state['loans'] as List) {
        if (loan['request_id'] == r['request_id']) {
          await _apply(r, Map<String, dynamic>.from(loan as Map));
          return;
        }
      }
      if (retryPending && r['loan_id'] == null) {
        await persist();
        await _submit(r);
      }
    } finally {
      busy = false;
    }
  }

  Future<void> recover() async {
    final r = reservation;
    if (r == null || busy || r['loan_id'] == null) return;
    busy = true;
    try {
      await _owner(r);
      final loan = await _service.returnLoan(r['loan_id'] as String) as Map;
      await _apply(r, Map<String, dynamic>.from(loan));
    } finally {
      busy = false;
    }
  }
}
