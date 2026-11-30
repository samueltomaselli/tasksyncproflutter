import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:to_do_app/model/task_model.dart';
import '../../data/network/firebase/firebase_services.dart';

typedef ConnectivityChecker = Future<List<ConnectivityResult>> Function();
typedef RemoteTaskUpdate = Future<void> Function(TaskModel task);
typedef RemoteTaskDelete = Future<void> Function(TaskModel task);

class DbHelper {
  DbHelper({
    Database? database,
    ConnectivityChecker? checkConnectivity,
    RemoteTaskUpdate? updateRemoteTask,
    RemoteTaskDelete? deleteRemoteTask,
    this.uploadTimeout = const Duration(seconds: 5),
  })  : _db = database,
        _checkConnectivity =
            checkConnectivity ?? (() => Connectivity().checkConnectivity()),
        _updateRemoteTask = updateRemoteTask ?? FirebaseService.updateTask,
        _deleteRemoteTask = deleteRemoteTask ??
            ((task) => FirebaseService.update(task.key!, 'show', 'no'));

  Database? _db;
  final ConnectivityChecker _checkConnectivity;
  final RemoteTaskUpdate _updateRemoteTask;
  final RemoteTaskDelete _deleteRemoteTask;

  /// How long creating a task waits for the server. Firebase does not fail
  /// on a network without internet, it waits, so the wait must be bounded.
  final Duration uploadTimeout;
  static final Map<String, Future<void>> _keyOperations = {};

  Future<T> _withKeyLock<T>(String key, Future<T> Function() operation) async {
    final previous = _keyOperations[key] ?? Future<void>.value();
    final current = Completer<void>();
    _keyOperations[key] = current.future;
    try {
      try {
        await previous;
      } catch (_) {
        // A failed operation must not prevent the next queued operation.
      }
      return await operation();
    } finally {
      current.complete();
      if (identical(_keyOperations[key], current.future)) {
        _keyOperations.remove(key);
      }
    }
  }

  Future<Database?> get db async {
    if (_db != null) {
      return _db;
    }
    final directory = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : await getApplicationSupportDirectory();
    String path = join(directory!.path, 'db');
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
    return _db;
  }

  /// Version 2 gives `time` and `status` the TEXT type and removes the
  /// column literally named `TEXT` that version 1 created by mistake.
  static const int schemaVersion = 2;

  static const List<String> taskTables = [
    'Tasks',
    'PendingUploads',
    'PendingDeletes',
  ];

  /// The columns of every task table, all TEXT. The first one is the key.
  /// A new column only needs to be added here.
  static const List<String> _taskColumns = [
    'key',
    'title',
    'category',
    'description',
    'image',
    'date',
    'time',
    'periority',
    'show',
    'progress',
    'status',
  ];

  static String _createTableSql(String table) {
    final columns = [
      '${_taskColumns.first} TEXT PRIMARY KEY',
      for (final column in _taskColumns.skip(1)) '$column TEXT',
    ];
    return 'CREATE TABLE $table(${columns.join(',')})';
  }

  static Future<void> createSchema(Database db, int version) async {
    for (final table in taskTables) {
      await db.execute(_createTableSql(table));
    }
  }

  static Future<void> upgradeSchema(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _migrateToVersion2(db);
    }
  }

  /// SQLite cannot change a column type, so each table is rebuilt and its
  /// rows copied over. It runs in one transaction: either every table is
  /// migrated or nothing changes and the saved tasks stay where they were.
  static Future<void> _migrateToVersion2(Database db) async {
    final columns = _taskColumns.join(',');
    await db.transaction((txn) async {
      for (final table in taskTables) {
        await txn.execute('ALTER TABLE $table RENAME TO ${table}_v1');
        await txn.execute(_createTableSql(table));
        await txn.execute(
            'INSERT INTO $table($columns) SELECT $columns FROM ${table}_v1');
        await txn.execute('DROP TABLE ${table}_v1');
      }
    });
  }

  /// Single source of truth for "is there a network?" used by every write.
  /// It only tells that a network is connected, not that internet works,
  /// which is why writes are queued first and dequeued after the upload.
  Future<bool> isOnline() async {
    final connection = await _checkConnectivity();
    return connection.contains(ConnectivityResult.wifi) ||
        connection.contains(ConnectivityResult.mobile) ||
        connection.contains(ConnectivityResult.ethernet);
  }

  Future<TaskModel> insert(TaskModel model) async {
    await _withKeyLock(model.key!, () => _insert(model));
    return model;
  }

  Future<void> _insert(TaskModel model) async {
    final dbClient = await db;
    // A local failure must reach the caller, so the form can show it.
    await dbClient!.insert(
      'PendingUploads',
      model.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (!await isOnline()) return;

    try {
      await _syncPendingUpload(model).timeout(uploadTimeout);
    } catch (_) {
      // The task stays in PendingUploads and syncPending() retries it.
    }
  }

  /// Stores a task that came from the server without uploading it again.
  Future<void> saveRemoteTask(TaskModel model) async {
    final dbClient = await db;
    await dbClient!.insert(
      'Tasks',
      model.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Retries every queued upload and deletion. Items that fail stay queued.
  Future<void> syncPending() async {
    if (!await isOnline()) return;
    for (final task in await getPendingUploads()) {
      try {
        await syncPendingUpload(task);
      } catch (_) {
        // Keep the item pending for the next retry.
      }
    }
    for (final task in await getPendingDeletes()) {
      try {
        await syncPendingDelete(task);
      } catch (_) {
        // Keep the deletion pending for the next retry.
      }
    }
  }

  Future<void> removeFromList(TaskModel model) async {
    await _withKeyLock(model.key!, () => _removeFromList(model));
  }

  Future<void> _removeFromList(TaskModel model) async {
    final dbClient = await db;
    final key = model.key!;
    final needsRemoteDelete = await dbClient!.transaction((transaction) async {
      final taskRows = await transaction.query(
        'Tasks',
        where: 'key = ?',
        whereArgs: [key],
      );
      final pendingRows = await transaction.query(
        'PendingUploads',
        where: 'key = ?',
        whereArgs: [key],
      );

      if (taskRows.isEmpty && pendingRows.isNotEmpty) {
        await transaction.delete(
          'PendingUploads',
          where: 'key = ?',
          whereArgs: [key],
        );
        return false;
      }
      if (taskRows.isEmpty) return false;

      await transaction.update(
        'Tasks',
        {'show': 'no'},
        where: 'key = ?',
        whereArgs: [key],
      );
      await transaction.delete(
        'PendingUploads',
        where: 'key = ?',
        whereArgs: [key],
      );
      await transaction.insert(
        'PendingDeletes',
        model.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return true;
    });
    if (!needsRemoteDelete) return;

    if (await isOnline()) {
      try {
        await _deleteRemoteTask(model);
        await dbClient.delete(
          'PendingDeletes',
          where: 'key = ?',
          whereArgs: [key],
        );
        return;
      } catch (_) {
        // Queue the deletion below so it can be retried.
      }
    }
  }

  Future<void> update(TaskModel model) async {
    var dbClient = await db;
    await dbClient!.update('Tasks', model.toMap(),
        where: 'key = ?', whereArgs: [model.key!]);
  }

  Future<void> updateAndSync(TaskModel model) async {
    await _withKeyLock(model.key!, () => _updateAndSync(model));
  }

  Future<void> _updateAndSync(TaskModel model) async {
    final dbClient = await db;
    final key = model.key!;
    await dbClient!.transaction((transaction) async {
      final pendingRows = await transaction.query(
        'PendingUploads',
        where: 'key = ?',
        whereArgs: [key],
      );
      final taskRows = await transaction.query(
        'Tasks',
        where: 'key = ?',
        whereArgs: [key],
      );

      if (pendingRows.isNotEmpty && taskRows.isEmpty) {
        await transaction.update(
          'PendingUploads',
          model.toMap(),
          where: 'key = ?',
          whereArgs: [key],
        );
      } else if (taskRows.isNotEmpty) {
        await transaction.update(
          'Tasks',
          model.toMap(),
          where: 'key = ?',
          whereArgs: [key],
        );
        await transaction.insert(
          'PendingUploads',
          model.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } else {
        throw StateError('Task $key was not found locally');
      }
    });

    if (!await isOnline()) return;

    try {
      await _syncPendingUpload(model);
    } catch (_) {
      // The local edit remains in PendingUploads and will be retried when the
      // connectivity listener fires again.
    }
  }

  /// Uploads a pending task and returns whether this call moved it out of
  /// PendingUploads. Another round may already have sent it.
  ///
  /// Gives up after [uploadTimeout] and frees the task's lock, so a write
  /// that never answers does not block the next retry of the same task.
  Future<bool> syncPendingUpload(TaskModel model) => _withKeyLock(
        model.key!,
        () => _syncPendingUpload(model).timeout(uploadTimeout),
      );

  Future<bool> _isPendingAsIs(Database dbClient, TaskModel model) async {
    final pendingRows = await dbClient.query(
      'PendingUploads',
      where: 'key = ?',
      whereArgs: [model.key],
    );
    // Compare through TaskModel: the table has a stray `TEXT` column (from the
    // `status,TEXT` typo in onCreate), so the raw row never equals model.toMap().
    return pendingRows.isNotEmpty &&
        mapEquals(TaskModel.fromMap(pendingRows.single).toMap(), model.toMap());
  }

  Future<bool> _syncPendingUpload(TaskModel model) async {
    final dbClient = await db;
    final key = model.key!;
    if (!await _isPendingAsIs(dbClient!, model)) return false;
    await _updateRemoteTask(model);
    // Edited again while uploading: the newer version stays pending.
    if (!await _isPendingAsIs(dbClient, model)) return false;

    final taskRows = await dbClient.query(
      'Tasks',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (taskRows.isEmpty) {
      await dbClient.insert(
        'Tasks',
        model.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await dbClient.update(
        'Tasks',
        model.toMap(),
        where: 'key = ?',
        whereArgs: [key],
      );
    }
    await dbClient.delete(
      'PendingUploads',
      where: 'key = ?',
      whereArgs: [key],
    );
    return true;
  }

  Future<void> syncPendingDelete(TaskModel model) async {
    await _withKeyLock(model.key!, () => _syncPendingDelete(model));
  }

  Future<void> _syncPendingDelete(TaskModel model) async {
    final dbClient = await db;
    await _deleteRemoteTask(model);
    await dbClient!.delete(
      'PendingDeletes',
      where: 'key = ?',
      whereArgs: [model.key!],
    );
  }

  Future<int> delete(String id, String table) async {
    var dbClient = await db;
    return await dbClient!.delete(table, where: 'key = ?', whereArgs: [id]);
  }

  Future<List<TaskModel>> getData() async {
    var dbClient = await db;
    final List<Map<String, Object?>> queryResult =
        await dbClient!.query('Tasks');
    return queryResult.map((e) => TaskModel.fromMap(e)).toList();
  }

  Future<List<TaskModel>> getPendingUploads() async {
    var dbClient = await db;
    final List<Map<String, Object?>> queryResult =
        await dbClient!.query('PendingUploads');
    return queryResult.map((e) => TaskModel.fromMap(e)).toList();
  }

  Future<List<TaskModel>> getDataWithPending() async {
    final tasksByKey = <String, TaskModel>{};
    for (final task in await getData()) {
      tasksByKey[task.key!] = task;
    }
    for (final pendingTask in await getPendingUploads()) {
      tasksByKey[pendingTask.key!] = pendingTask;
    }
    return tasksByKey.values.toList();
  }

  Future<List<TaskModel>> getPendingDeletes() async {
    var dbClient = await db;
    final List<Map<String, Object?>> queryResult =
        await dbClient!.query('PendingDeletes');
    return queryResult.map((e) => TaskModel.fromMap(e)).toList();
  }

  Future<bool> isRowExists(String id, String table) async {
    var dbClient = await db;
    var count = await dbClient!.query(table, where: 'key = ?', whereArgs: [id]);

    return count.isNotEmpty;
  }

  Future<void> clearAllData() async {
    final dbClient = await db;
    await dbClient!.delete('Tasks');
    await dbClient.delete('PendingUploads');
    await dbClient.delete('PendingDeletes');
  }
}
