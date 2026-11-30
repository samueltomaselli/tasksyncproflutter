// Covers the retry policy strategy (REUSO01):
// - ExponentialBackoffRetryPolicy doubles the wait after each failed round
//   and stops at a ceiling, with configurable first wait and ceiling.
// - HomeController asks the RetryPolicy it receives how long to wait, so a
//   new rule only needs a new RetryPolicy, not a change in the controller.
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
import 'package:to_do_app/view%20model/services/retry_policy.dart';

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

/// Retries right away and records which attempt numbers it was asked for.
class _ImmediateRetryPolicy implements RetryPolicy {
  final asked = <int>[];

  @override
  Duration nextDelay(int attempt) {
    asked.add(attempt);
    return Duration.zero;
  }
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
  group('ExponentialBackoffRetryPolicy', () {
    test('starts at 5 s, doubles and stops at 5 min by default', () {
      const policy = ExponentialBackoffRetryPolicy();

      expect(
        List.generate(8, policy.nextDelay),
        const [
          Duration(seconds: 5),
          Duration(seconds: 10),
          Duration(seconds: 20),
          Duration(seconds: 40),
          Duration(seconds: 80),
          Duration(seconds: 160),
          Duration(minutes: 5),
          Duration(minutes: 5),
        ],
      );
    });

    test('uses the first wait and ceiling it is given', () {
      const policy = ExponentialBackoffRetryPolicy(
        firstDelay: Duration(seconds: 5),
        maxDelay: Duration(seconds: 60),
      );

      expect(
        List.generate(6, policy.nextDelay),
        const [
          Duration(seconds: 5),
          Duration(seconds: 10),
          Duration(seconds: 20),
          Duration(seconds: 40),
          Duration(seconds: 60),
          Duration(seconds: 60),
        ],
      );
    });

    test('does not overflow after many failed rounds', () {
      const policy = ExponentialBackoffRetryPolicy();

      expect(policy.nextDelay(1000), const Duration(minutes: 5));
    });
  });

  group('HomeController with a RetryPolicy', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    late Directory tempDir;
    late _FakeConnectivityPlatform connectivity;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('retry_policy_test_');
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
      Get.testMode = true;
    });

    tearDown(() async {
      Get.reset();
      await connectivity.changes.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('waits what the policy says, counting the failed rounds', () async {
      await _insertPending('flaky');
      final attempts = <String>[];
      final policy = _ImmediateRetryPolicy();
      final controller = Get.put(HomeController(
        dbHelper: DbHelper(updateRemoteTask: (task) async {
          attempts.add(task.key!);
          // Fails in the first three rounds, works in the fourth.
          if (attempts.length <= 3) throw Exception('no internet');
        }),
        syncFailedCallback: (_) {},
        syncSucceededCallback: (_) {},
        retryPolicy: policy,
      ));
      // Opening the home with a pending task asks the policy for the first
      // wait; no connectivity event is needed, like a Wi-Fi without internet.
      await controller.getTaskData();
      await _waitFor(() => controller.pendingCount.value == 0);

      expect(attempts, hasLength(4));
      // Once when the home opened, then after each of the 3 failed rounds.
      expect(policy.asked, [0, 1, 2, 3]);
      expect(controller.hasScheduledRetry, isFalse);
    });

    test('uses the exponential backoff when no policy is given', () async {
      final controller = HomeController(
          syncFailedCallback: (_) {}, syncSucceededCallback: (_) {});
      // The constructor opens the database; let it finish before tearDown
      // deletes the folder.
      await controller.getTaskData();

      expect(controller.retryPolicy, isA<ExponentialBackoffRetryPolicy>());
    });
  });
}
