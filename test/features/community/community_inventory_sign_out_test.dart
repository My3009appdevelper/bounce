import 'package:bounce_ball/features/community/community_inventory.dart';
import 'package:bounce_ball/features/community/community_service.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Servidor de Comunidad falso: guarda las asignaciones y anota qué se regresó.
class _FakeCommunityService extends CommunityService {
  _FakeCommunityService(this.assignments);

  List<Map<String, dynamic>> assignments;
  final recalledIds = <String>[];
  Object? stateError;
  Object? recallError;

  Map<String, dynamic> _state() => {
    'pet_assignments': [
      for (final assignment in assignments)
        Map<String, dynamic>.from(assignment),
    ],
    'server_time': DateTime.now().toUtc().toIso8601String(),
    'unlocked_artworks': const <Object>[],
  };

  @override
  Future<dynamic> playerState() async {
    if (stateError != null) throw stateError!;
    return _state();
  }

  @override
  Future<dynamic> recallPet(String assignmentId) async {
    if (recallError != null) throw recallError!;
    recalledIds.add(assignmentId);
    assignments = [
      for (final assignment in assignments)
        if (assignment['id'] != assignmentId) assignment,
    ];
    return _state();
  }
}

Map<String, dynamic> _assignment(String id) => {
  'id': id,
  'room_id': 'room-1',
  'pet_id': 'pet-$id',
  'level': 1,
  'pixels_per_second': 2,
  'return_at': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 2))
      .toIso8601String(),
};

void main() {
  late HomeSimulation home;

  setUp(() {
    home = HomeSimulation(Progress());
  });

  tearDown(() {
    home.dispose();
  });

  CommunityInventory inventoryFor(_FakeCommunityService service) =>
      CommunityInventory(
        home,
        () async {},
        service: service,
        ensureSession: () async {},
        currentUserId: () => 'guest-user',
      );

  test('a guest recalls every working pet before signing out', () async {
    final service = _FakeCommunityService([_assignment('a'), _assignment('b')]);
    final inventory = inventoryFor(service);
    addTearDown(inventory.dispose);

    await inventory.recallAllPets();

    expect(service.recalledIds, ['a', 'b']);
    expect(service.assignments, isEmpty);
    expect(inventory.activePets, isEmpty);
    expect(inventory.workingPetIds.value, isEmpty);
  });

  test('a player without working pets recalls nothing', () async {
    final service = _FakeCommunityService([]);
    final inventory = inventoryFor(service);
    addTearDown(inventory.dispose);

    await inventory.recallAllPets();

    expect(service.recalledIds, isEmpty);
  });

  test(
    'without a readable state nothing is recalled and the error is kept',
    () async {
      final service = _FakeCommunityService([_assignment('a')])
        ..stateError = StateError('offline');
      final inventory = inventoryFor(service);
      addTearDown(inventory.dispose);

      await expectLater(inventory.recallAllPets(), throwsStateError);

      expect(service.recalledIds, isEmpty);
      expect(service.assignments, hasLength(1));
    },
  );

  test('a failed recall keeps the pet working and reports the error', () async {
    final service = _FakeCommunityService([_assignment('a')])
      ..recallError = StateError('offline');
    final inventory = inventoryFor(service);
    addTearDown(inventory.dispose);

    await expectLater(inventory.recallAllPets(), throwsStateError);

    expect(service.recalledIds, isEmpty);
    expect(service.assignments, hasLength(1));
    expect(inventory.busy, isFalse);
  });
}
