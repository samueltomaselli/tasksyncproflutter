import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:to_do_app/data/network/firebase/firebase_mode.dart';
import 'package:to_do_app/data/network/firebase/firebase_services.dart';
import 'package:to_do_app/data/shared%20pref/shared_pref.dart';
import 'package:to_do_app/utils/utils.dart';
import 'package:to_do_app/view%20model/DbHelper/db_helper.dart';
import 'package:to_do_app/view%20model/services/retry_policy.dart';
import 'package:to_do_app/view/new%20task/new_task.dart';
import '../../model/task_model.dart';
import '../../res/routes/routes.dart';

class HomeController extends GetxController {
  RxMap userData = {}.obs;
  RxString name = ''.obs;
  RxString email = ''.obs;
  RxString fullName = ''.obs;
  RxBool focus = false.obs;
  RxBool hasText = false.obs;
  RxInt taskCount = 0.obs;
  // Tasks saved only on this device, still waiting to be uploaded.
  RxInt pendingCount = 0.obs;

  final RxSet<String> pendingKeys = <String>{}.obs;
  RxBool hasData = false.obs;
  final DbHelper db;
  // Called with the number of tasks that could not be uploaded in a sync round.
  final void Function(int failed) onSyncFailed;
  // Called with the number of pending tasks uploaded in a sync round.
  final void Function(int synced) onSyncSucceeded;
  // How long logout waits for pending uploads before giving up.
  final Duration logoutSyncTimeout;
  // Decides how long to wait before the next sync round when tasks are still
  // pending (Strategy: pass another RetryPolicy to change the rule).
  final RetryPolicy retryPolicy;
  bool _syncingOnReconnect = false;
  // Failed count of the last warning, so the same warning is not repeated.
  int _lastReportedFailed = 0;
  // Next sync round, scheduled while PendingUploads is not empty. A Wi-Fi
  // without internet sends no connectivity event, so nothing else retries.
  Timer? _retryTimer;
  int _retryAttempt = 0;
  // Set on logout and onClose so no retry runs for a finished session.
  bool _retriesStopped = false;
  RxList list = [].obs;
  Connectivity? connectivity;
  final List<StreamSubscription> _subscriptions = [];
  final searchController = TextEditingController().obs;
  HomeController({
    DbHelper? dbHelper,
    void Function(int failed)? syncFailedCallback,
    void Function(int synced)? syncSucceededCallback,
    this.logoutSyncTimeout = const Duration(seconds: 10),
    RetryPolicy? retryPolicy,
    // Shortcut for a rule written as a function; ignored if [retryPolicy]
    // is given.
    Duration Function(int attempt)? retryDelay,
  })  : db = dbHelper ?? DbHelper(),
        onSyncFailed = syncFailedCallback ?? Utils.showSyncFailed,
        onSyncSucceeded = syncSucceededCallback ?? Utils.showSyncSucceeded,
        retryPolicy = retryPolicy ??
            (retryDelay != null
                ? FunctionRetryPolicy(retryDelay)
                : const ExponentialBackoffRetryPolicy()) {
    // if name not loaded
    if (userData['NAME'] == null) {
      getUserData();
    }
    getTaskData();
  }

  // Get.put builds a new controller each time a widget calls it, but only the
  // registered one is initialized, so the listeners must live here.
  @override
  void onInit() {
    super.onInit();
    if (kUseFirebase) {
      String str = FirebaseService.auth.currentUser!.email.toString();
      String node = str.substring(0, str.indexOf('@'));
      // listener for changing live database
      _subscriptions.add(FirebaseDatabase.instance
          .ref('Tasks')
          .child(node)
          .onValue
          .listen((event) async {
        // check if live database has more child than local

        getTaskData();
        for (var element in event.snapshot.children) {
          if (!await db.isRowExists(
              element.child('key').value.toString(), 'Tasks')) {
            db
                .saveRemoteTask(TaskModel.fromFirebase(element.value as Map))
                .then((value) {
              getTaskData();
            });
          }
        }
      }));

      _subscriptions.add(FirebaseDatabase.instance
          .ref('Tasks')
          .child(node)
          .onChildChanged
          .listen((event) async {
        // check if live database has more child than local
        getTaskData();
        for (var element in event.snapshot.children) {
          db.update(TaskModel.fromFirebase(element.value as Map)).then((value) {
            getTaskData();
          });
        }
      }));
    }
    connectivity = Connectivity();
    // listener for internet state
    _subscriptions
        .add(connectivity!.onConnectivityChanged.listen((event) async {
      if (event.contains(ConnectivityResult.mobile) ||
          event.contains(ConnectivityResult.wifi) ||
          event.contains(ConnectivityResult.ethernet)) {
        await _syncAndReport();
      }
    }));
    // Retry what an earlier session could not upload, e.g. on a Wi-Fi
    // without internet, where no connectivity change event fires.
    db.isOnline().then((online) {
      if (online) _syncAndReport();
    });
  }

  @override
  void onClose() {
    _stopRetries();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.onClose();
  }

  checkData() {
    int count = 0;
    for (int i = 0; i < list.length; i++) {
      if (list[i].show == 'yes') {
        count++;
      }
    }
    if (count > 0) {
      hasData.value = true;
      taskCount.value = count;
    } else {
      hasData.value = false;
      taskCount.value = 0;
    }
  }

  popupMenuSelected(int value, int index, BuildContext context) async {
    if (value == 1) {
      NewTask(MediaQuery.sizeOf(context), task: list[index]);
    } else if (value == 2) {
      Utils.showWarningDailog(context, () => removeFromList(index));
    }
  }

  /// Uploads and deletes what is pending and tells the user what failed.
  Future<void> _syncAndReport() async {
    // Connectivity can flap; one round at a time, one message per round.
    if (_syncingOnReconnect) return;
    _syncingOnReconnect = true;
    try {
      final (:synced, :failed) = await _uploadPending();
      final deletes = await db.getPendingDeletes();
      for (int i = 0; i < deletes.length; i++) {
        try {
          await db.syncPendingDelete(deletes[i]);
        } catch (e) {
          // Keep the deletion pending for a later retry.
          debugPrint('Could not delete task ${deletes[i].key}: $e');
        }
      }
      await getTaskData();
      if (synced > 0) onSyncSucceeded(synced);
      _reportFailures(failed);
      _scheduleRetryIfPending();
    } finally {
      _syncingOnReconnect = false;
    }
  }

  /// The wait used when no RetryPolicy is given.
  static Duration defaultRetryDelay(int attempt) =>
      const ExponentialBackoffRetryPolicy().nextDelay(attempt);

  bool get hasScheduledRetry => _retryTimer?.isActive ?? false;

  void _scheduleRetryIfPending() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_retriesStopped) return;
    if (pendingCount.value == 0) {
      _retryAttempt = 0;
      return;
    }
    _retryTimer = Timer(retryPolicy.nextDelay(_retryAttempt++), () {
      _retryTimer = null;
      if (!_retriesStopped) _syncAndReport();
    });
  }

  /// Schedules a retry when tasks became pending outside a sync round, e.g.
  /// a task saved from the form whose upload timed out. Keeps a retry that
  /// is already scheduled, and leaves the rest to a round in progress.
  void _ensureRetryScheduled() {
    // Only the registered controller (onInit ran) owns the retries; others
    // never get onClose and would leave a timer behind.
    if (!initialized || _retriesStopped || _syncingOnReconnect) return;
    if (hasScheduledRetry || pendingCount.value == 0) return;
    _scheduleRetryIfPending();
  }

  void _stopRetries() {
    _retriesStopped = true;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _reportFailures(int failed) {
    if (failed > 0 && failed != _lastReportedFailed) onSyncFailed(failed);
    _lastReportedFailed = failed;
  }

  /// Tries to upload every task in PendingUploads and returns how many could
  /// not be uploaded. Those stay pending so a later round can retry them.
  Future<int> syncPendingUploads() async => (await _uploadPending()).failed;

  Future<({int synced, int failed})> _uploadPending() async {
    var synced = 0;
    var failed = 0;
    for (final task in await db.getPendingUploads()) {
      try {
        // Bounded by db.uploadTimeout inside the task's lock: Firebase waits
        // instead of failing on a network without internet.
        if (await db.syncPendingUpload(task)) synced++;
      } catch (e) {
        failed++;
        debugPrint('Could not upload task ${task.key}: $e');
      }
    }
    return (synced: synced, failed: failed);
  }

  Future<int> countPendingUploads() async {
    return (await db.getPendingUploads()).length;
  }

  Future<bool> isOnline() => db.isOnline();

  /// Tries to upload every pending task before the session is cleared and
  /// returns how many are still pending. Firebase writes wait for the server
  /// instead of failing on a bad connection, so this gives up after
  /// [logoutSyncTimeout] and counts whatever did not finish as still pending.
  Future<int> syncBeforeLogout() async {
    try {
      await syncPendingUploads().timeout(logoutSyncTimeout);
    } on TimeoutException {
      debugPrint('Gave up uploading pending tasks after $logoutSyncTimeout');
    }
    await getTaskData();
    return pendingCount.value;
  }

  getTaskData() async {
    list.value = await db.getDataWithPending();
    final pending = await db.getPendingUploads();
    pendingKeys.assignAll(pending.map((task) => task.key!));
    pendingCount.value = pending.length;
    checkData();
    _ensureRetryScheduled();
  }

  bool isPending(String? key) => key != null && pendingKeys.contains(key);

  Future<List<TaskModel>> getFututeData() {
    return db.getData();
  }

  onClear(BuildContext context) {
    searchController.value.text = '';
    hasText.value = false;
    onTapOutside(context);
  }

  onTapOutside(BuildContext context) {
    focus.value = false;
    FocusScope.of(context).unfocus();
  }

  checkText() {
    hasText.value = searchController.value.text.toString().isNotEmpty;
  }

  onTapField() {
    focus.value = true;
  }

  getUserData() async {
    userData.value = await UserPref.getUser();
    getName();
    getFullName();
    getEmail();
  }

  void getName() {
    final fullName = userData['NAME'].toString();
    final spaceIndex = fullName.indexOf(' ');

    if (spaceIndex != -1) {
      name.value = fullName.substring(0, spaceIndex);
    } else {
      name.value = fullName;
    }
  }

  void getFullName() {
    final name = userData['NAME'].toString();

    fullName.value = name;
  }

  void getEmail() {
    final fullEmail = userData['EMAIL'].toString();

    email.value = fullEmail;
  }

  Future<void> logout() async {
    _stopRetries();
    await FirebaseService.logout();
    await db.clearAllData();
    list.clear();
    userData.value = {};
    name.value = '';
    hasData.value = false;
    taskCount.value = 0;
    pendingCount.value = 0;
    pendingKeys.clear();
    Get.offAllNamed(Routes.signInScreen);
  }

  removeFromList(int index) {
    db
        .removeFromList(TaskModel(
            key: list[index].key,
            status: list[index].status,
            progress: list[index].progress,
            time: list[index].time,
            date: list[index].date,
            priority: list[index].priority,
            description: list[index].description,
            category: list[index].category,
            title: list[index].title,
            image: list[index].image,
            show: 'no'))
        .then((value) {
      getTaskData();
    });
  }
}
