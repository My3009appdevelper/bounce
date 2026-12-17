import 'package:bounce_ball/features/profile/data/guest_exit_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryGuestExitStore implements GuestExitStore {
  GuestExitRecord? record;

  @override
  Future<GuestExitRecord?> load() async => record;

  @override
  Future<void> save(GuestExitRecord value) async => record = value;

  @override
  Future<void> clear() async => record = null;
}

class _FakeGuestExitRemote implements GuestExitRemote {
  String nextKey = 'key-1';
  int? finishResult = 3;
  Object? finishError;
  final List<String> finishedKeys = [];

  @override
  Future<String> issueKey() async => nextKey;

  @override
  Future<int?> finish(String key) async {
    finishedKeys.add(key);
    final error = finishError;
    if (error != null) throw error;
    return finishResult;
  }
}

void main() {
  late _MemoryGuestExitStore store;
  late _FakeGuestExitRemote remote;
  late GuestExitService service;

  setUp(() {
    store = _MemoryGuestExitStore();
    remote = _FakeGuestExitRemote();
    service = GuestExitService(remote: remote, store: store);
  });

  test('antes de cambiar guarda la clave sin marcar al invitado', () async {
    await service.prepareBeforeSwitch('guest-1');

    expect(store.record?.guestUserId, 'guest-1');
    expect(store.record?.key, 'key-1');
    expect(store.record?.cloudChosen, isFalse);
    expect(remote.finishedKeys, isEmpty);
  });

  test('Guardado local borra la clave y no marca al invitado', () async {
    await service.prepareBeforeSwitch('guest-1');

    await service.discard();

    expect(store.record, isNull);
    expect(remote.finishedKeys, isEmpty);
  });

  test('Progreso de la nube marca al invitado con su clave', () async {
    await service.prepareBeforeSwitch('guest-1');

    await service.markCloudChosen('account-x');

    expect(remote.finishedKeys, ['key-1']);
    expect(store.record, isNull);
  });

  test('sin internet la marca queda pendiente y se reintenta', () async {
    await service.prepareBeforeSwitch('guest-1');
    remote.finishError = StateError('offline');

    await service.markCloudChosen('account-x');

    expect(store.record?.cloudChosen, isTrue);
    expect(remote.finishedKeys, ['key-1']);

    remote.finishError = null;
    await service.retryPending('account-x');

    expect(remote.finishedKeys, ['key-1', 'key-1']);
    expect(store.record, isNull);
  });

  test('mientras el celular sigue siendo el invitado no marca nada', () async {
    await service.prepareBeforeSwitch('guest-1');

    await service.retryPending('guest-1');

    expect(store.record?.cloudChosen, isFalse);
    expect(remote.finishedKeys, isEmpty);
  });

  test('un nuevo cambio de cuenta reemplaza la clave anterior', () async {
    await service.prepareBeforeSwitch('guest-1');
    remote.nextKey = 'key-2';

    await service.prepareBeforeSwitch('guest-2');

    expect(store.record?.guestUserId, 'guest-2');
    expect(store.record?.key, 'key-2');
  });

  test('sin elegir nube no se llama a finish', () async {
    await service.prepareBeforeSwitch('guest-1');

    await service.retryPending('account-x');

    expect(store.record?.cloudChosen, isFalse);
    expect(remote.finishedKeys, isEmpty);
  });

  test('una clave que ya no sirve se borra', () async {
    await service.prepareBeforeSwitch('guest-1');
    remote.finishResult = null;

    await service.markCloudChosen('account-x');

    expect(store.record, isNull);
    expect(remote.finishedKeys, ['key-1']);
  });

  test('el registro local se lee solo si es válido', () {
    final record = GuestExitRecord.fromJson({
      'guest_user_id': 'guest-1',
      'key': 'key-1',
      'cloud_chosen': true,
    });

    expect(record?.guestUserId, 'guest-1');
    expect(record?.cloudChosen, isTrue);
    expect(GuestExitRecord.fromJson({'guest_user_id': ''}), isNull);
    expect(GuestExitRecord.fromJson('no es un registro'), isNull);
  });
}
