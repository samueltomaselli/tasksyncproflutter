// Covers the automatic retry of pending uploads (US03):
// - When a round leaves tasks in PendingUploads, the controller schedules a
//   new round by itself, so a task whose upload timed out is sent later
//   without a new connectivity event and without reopening the app.
// - Nothing stays scheduled once the queue is empty.
// - Logout and closing the controller cancel the next retry.
// - Retries that keep failing do not repeat the "Not synced" warning.
// - The default wait between retries grows and has a ceiling.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:to_do_app/model/task_model.dart';
import 'package:to_do_app/view%20model/DbHelper/db_helper.dart';
import 'package:to_do_app/view%20model/controller/home_controller.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _FakeConnectivityPlatform extends ConnectivityPlatform {
  final changes = StreamController<List<ConnectivityResult>>.broadcast();
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [ConnectivityResult.none];
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;
}

TaskModel _task(String key) => TaskModel(
      key: key,
      title: 'Task $key',
      category: 'Work',
      description: 'Created offline',
      image: 'assets/images/back1.jpg',
      priority: Priority.high,
      time: '09:00 AM',
      date: '10 Sep 2026',
      show: 'yes',
      progress: '10',
      status: 'unComplete',
    );

Future<void> _insertPending(String key) async {
  final rawDb = await DbHelper().db;
  await rawDb!.insert('PendingUploads', _task(key).toMap());
}

const _uploadTimeout = Duration(milliseconds: 50);
const _retryDelay = Duration(milliseconds: 50);
// Longer than a whole failed round, so a test can act between two rounds.
const _slowRetryDelay = Duration(milliseconds: 400);

/// A DbHelper that counts every upload attempt in [attempts]. While
/// [failing] returns true, an upload takes longer than [_uploadTimeout] and
/// then fails, like a Firebase write on a Wi-Fi without internet.
DbHelper _dbHelper(List<String> attempts, bool Function() failing) {
  return DbHelper(
    uploadTimeout: _uploadTimeout,
    updateRemoteTask: (task) async {
      attempts.add(task.key!);
      if (failing()) {
        await Future<void>.delayed(_uploadTimeout * 2);
        throw Exception('no internet');
      }
    },
  );
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Condition not met within 5 seconds');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDir;
  late _FakeConnectivityPlatform connectivity;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sync_retry_test_');
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    connectivity = _FakeConnectivityPlatform();
    ConnectivityPlatform.instance = connectivity;
    SharedPreferences.setMockInitialValues({
      'NAME': 'Test User',
      'EMAIL': 'test@example.com',
      'PASSWORD': 'secret',
      'NODE': 'test',
      'TOKEN': 'token-abc',
    });
    Get.reset();
    // After reset: logout navigates, which needs test mode without an app.
    Get.testMode = true;
  });

  tearDown(() async {
    Get.reset();
    await connectivity.changes.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
      'uploads a task that timed out on the next retry, '
      'without a new connectivity event', () async {
    await _insertPending('slow');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => attempts.length == 1),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await _waitFor(() => controller.pendingCount.value == 0);

    expect(attempts, ['slow', 'slow']);
    expect(await controller.db.getPendingUploads(), isEmpty);
  });

  test('schedules nothing once the queue is empty', () async {
    await _insertPending('slow');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => attempts.length == 1),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await _waitFor(() => controller.pendingCount.value == 0);
    await Future<void>.delayed(_retryDelay * 4);

    expect(controller.hasScheduledRetry, isFalse);
    expect(attempts, hasLength(2));
  });

  test('a round that uploads everything schedules no retry', () async {
    await _insertPending('good');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => false),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await _waitFor(() => controller.pendingCount.value == 0);

    expect(controller.hasScheduledRetry, isFalse);
  });

  test('runs nothing after logout', () async {
    await _insertPending('slow');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => true),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _slowRetryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    // Wait for the first round to end; the next retry is still far away.
    await _waitFor(() => attempts.isNotEmpty);
    await Future<void>.delayed(_uploadTimeout * 3);
    expect(controller.hasScheduledRetry, isTrue);
    await controller.logout();
    final attemptsAtLogout = attempts.length;

    // Something pending again (e.g. another account on the same device)
    // must not be picked up by a retry left over from the old session.
    await _insertPending('next-session');
    await Future<void>.delayed(_slowRetryDelay * 2);

    expect(controller.hasScheduledRetry, isFalse);
    expect(attempts, hasLength(attemptsAtLogout));
  });

  test('runs nothing after the controller is closed', () async {
    await _insertPending('slow');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => true),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _slowRetryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    // Wait for the first round to end; the next retry is still far away.
    await _waitFor(() => attempts.isNotEmpty);
    await Future<void>.delayed(_uploadTimeout * 3);
    expect(controller.hasScheduledRetry, isTrue);
    await Get.delete<HomeController>();
    final attemptsAtClose = attempts.length;
    await Future<void>.delayed(_slowRetryDelay * 2);

    expect(controller.hasScheduledRetry, isFalse);
    expect(attempts, hasLength(attemptsAtClose));
  });

  test('retries that keep failing do not repeat the warning', () async {
    await _insertPending('slow');
    final attempts = <String>[];
    final reported = <int>[];
    final controller = Get.put(HomeController(
      dbHelper: _dbHelper(attempts, () => true),
      syncFailedCallback: reported.add,
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await _waitFor(() => attempts.length >= 3);
    await Get.delete<HomeController>();

    expect(reported, [1]);
  });

  test(
      'retries a task whose first upload timed out while saving it '
      'from the form, without a connectivity event', () async {
    final attempts = <String>[];
    final db = DbHelper(
      uploadTimeout: _uploadTimeout,
      // Wi-Fi is on the whole time, so no connectivity event is sent.
      checkConnectivity: () async => [ConnectivityResult.wifi],
      updateRemoteTask: (task) async {
        attempts.add(task.key!);
        if (attempts.length == 1) {
          await Future<void>.delayed(_uploadTimeout * 2);
          throw Exception('no internet');
        }
      },
    );
    // The home screen opens with an empty queue.
    final controller = Get.put(HomeController(
      dbHelper: db,
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();
    // Let the round started on open finish, so the user saves later.
    await Future<void>.delayed(_retryDelay * 4);
    expect(controller.hasScheduledRetry, isFalse);

    // Same steps as AddTaskController.saveTask for a new task.
    await db.insert(_task('from-form'));
    await controller.getTaskData();

    await _waitFor(() => controller.pendingCount.value == 0);
    expect(attempts, ['from-form', 'from-form']);
  });

  test('retries reach the server while the first upload never answers',
      () async {
    await _insertPending('stuck');
    final attempts = <String>[];
    final controller = Get.put(HomeController(
      dbHelper: DbHelper(
        uploadTimeout: _uploadTimeout,
        updateRemoteTask: (task) {
          attempts.add(task.key!);
          // The first write stays open forever, the next one works.
          return attempts.length == 1
              ? Completer<void>().future
              : Future<void>.value();
        },
      ),
      syncFailedCallback: (_) {},
      syncSucceededCallback: (_) {},
      retryDelay: (_) => _retryDelay,
    ));
    await controller.getTaskData();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await _waitFor(() => controller.pendingCount.value == 0);

    expect(attempts, ['stuck', 'stuck']);
    expect(await controller.db.getPendingUploads(), isEmpty);
  });

  test('the default wait grows after each failed round, up to a ceiling', () {
    final waits = List.generate(10, HomeController.defaultRetryDelay);

    expect(waits.first, const Duration(seconds: 5));
    for (var i = 1; i < waits.length; i++) {
      expect(waits[i], greaterThanOrEqualTo(waits[i - 1]));
    }
    expect(waits[1], greaterThan(waits[0]));
    expect(waits.last, const Duration(minutes: 5));
  });
}
