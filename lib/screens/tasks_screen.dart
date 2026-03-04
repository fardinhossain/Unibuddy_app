import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:appwrite/appwrite.dart';
import '../models/task.dart';
import '../services/notification_service.dart';
import '../services/appwrite_holder.dart';
import '../widgets/task_alarm_dialog.dart';

// Appwrite IDs for Tasks. Set _tasksColId to '' to disable cloud sync (local-only)
const String _dbId = '68aa187c00265475d0d5';
const String _tasksColId = 'tasks';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Task> tasks = [];
  bool showCompleted = true;
  bool _isRefreshing = false;
  bool _initializing = true;
  final Set<String> _deletingIds = <String>{};
  String? _currentUid; // cache user id for delete state persistence
  bool _isOffline = false; // track offline state
  final Set<String> _pendingSyncIds = <String>{}; // tasks waiting to sync to cloud

  @override
  void initState() {
    super.initState();
  _load();
  }

  Future<void> _load() async {
    final uid = await _getUserId();
    _currentUid = uid;
    await _loadDeletingIds(uid);
    await _loadPendingSyncIds(uid);
    // 1) Show local cache immediately for instant UI
    final local = await _loadLocal(uid);
    final willRefresh = uid != null && AppwriteHolder.databases != null && _tasksColId.isNotEmpty;
    if (mounted) setState(() {
      tasks = local;
      _initializing = false;
      if (willRefresh) _isRefreshing = true; // pre-mark to avoid empty-state flash
    });
    
    // 2) Schedule notifications for all loaded tasks
    await _scheduleNotificationsForAllTasks();
    
    // 3) Refresh from cloud in background (only when logged in and online)
    _refreshFromCloud();
  }  Future<void> _persist() async => _saveTasks(tasks);

  // Persist pending deleting IDs so they survive app restarts until remote delete confirmed
  String _deleteKey(String? uid) => 'tasks_pending_delete_${uid ?? 'guest'}';
  Future<void> _saveDeletingIds() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_deleteKey(_currentUid), _deletingIds.toList());
  }
  Future<void> _loadDeletingIds(String? uid) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_deleteKey(uid));
    if (list != null) {
      _deletingIds
        ..clear()
        ..addAll(list);
    }
  }

  // Persist pending sync IDs for offline-created/modified tasks
  String _syncKey(String? uid) => 'tasks_pending_sync_${uid ?? 'guest'}';
  Future<void> _savePendingSyncIds() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_syncKey(_currentUid), _pendingSyncIds.toList());
  }
  Future<void> _loadPendingSyncIds(String? uid) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_syncKey(uid));
    if (list != null) {
      _pendingSyncIds
        ..clear()
        ..addAll(list);
    }
  }

  // ===== Storage & Cloud Sync (inlined) =====
  String _cacheKey(String? uid) => 'tasks_v1_${uid ?? 'guest'}';

  Future<String?> _getUserId() async {
    try {
      final acc = AppwriteHolder.account;
      if (acc == null) return null;
      final me = await acc.get();
      return me.$id;
    } catch (_) {
      return null;
    }
  }

  // local-first, cloud-refresh path implemented via _load() + _refreshFromCloud

  Future<List<Task>> _loadLocal(String? uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey(uid));
    if (raw != null && raw.isNotEmpty) {
      return Task.decodeList(raw);
    }
    // One-time migration from legacy global key
    const legacyKey = 'tasks_v1';
    final legacyRaw = prefs.getString(legacyKey);
    if (legacyRaw != null && legacyRaw.isNotEmpty) {
      final legacyTasks = Task.decodeList(legacyRaw);
      await prefs.setString(_cacheKey(uid), Task.encodeList(legacyTasks));
      await prefs.remove(legacyKey);
      return legacyTasks;
    }
    return [];
  }

  Future<void> _refreshFromCloud() async {
    final uid = await _getUserId();
    // Only when logged in and cloud configured
    if (uid == null) return;
    final db = AppwriteHolder.databases;
    if (db == null || _tasksColId.isEmpty) return;
    
    try {
      if (mounted) setState(() => _isRefreshing = true);
      
      // First sync any pending local changes to cloud
      await _syncPendingToCloud();
      
      final res = await db.listDocuments(
        databaseId: _dbId,
        collectionId: _tasksColId,
        queries: [
          Query.equal('userId', uid),
          Query.orderDesc(r'$updatedAt'),
        ],
      );
      final cloud = res.documents
        .map((d) => Task.fromJson(d.data))
        .where((t) => !_deletingIds.contains(t.id))
        .toList();
      final prefs = await SharedPreferences.getInstance();
      final encoded = Task.encodeList(cloud);
      final currentEncoded = Task.encodeList(tasks);
      if (encoded != currentEncoded) {
        await prefs.setString(_cacheKey(uid), encoded);
        if (mounted) setState(() => tasks = cloud);
        // Reschedule notifications for updated tasks
        await _scheduleNotificationsForAllTasks();
      } else {
        // Keep cache fresh anyway
        await prefs.setString(_cacheKey(uid), encoded);
      }
      
      // Mark as online since we successfully communicated with cloud
      if (mounted) setState(() => _isOffline = false);
    } catch (e) {
      // Network error - mark as offline
      if (mounted) setState(() => _isOffline = true);
      print('Cloud sync failed (offline mode): $e');
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _onRefresh() async {
    await _refreshFromCloud();
  }

  Future<void> _saveTasks(List<Task> tasks) async {
    final uid = await _getUserId();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey(uid), Task.encodeList(tasks));

    // If offline or no cloud config, just mark tasks for sync later
    final db = AppwriteHolder.databases;
    if (db == null || _tasksColId.isEmpty || _isOffline) {
      // Add all task IDs to pending sync
      for (final t in tasks) {
        _pendingSyncIds.add(t.id);
      }
      await _savePendingSyncIds();
      return;
    }

    // Online: try to sync immediately
    await _syncTasksToCloud(tasks);
  }

  Future<void> _syncTasksToCloud(List<Task> tasks) async {
    final uid = await _getUserId();
    final db = AppwriteHolder.databases;
    if (db == null || _tasksColId.isEmpty || uid == null) return;

    for (final t in tasks) {
      try {
        await db.updateDocument(
          databaseId: _dbId,
          collectionId: _tasksColId,
          documentId: t.id,
          data: {
            ...t.toJson(),
            'userId': uid,
          },
        );
        // Success: remove from pending sync
        _pendingSyncIds.remove(t.id);
      } on AppwriteException catch (e) {
        if (e.code == 404) {
          try {
            await db.createDocument(
              databaseId: _dbId,
              collectionId: _tasksColId,
              documentId: t.id,
              data: {
                ...t.toJson(),
                'userId': uid,
              },
              permissions: [
                Permission.read(Role.user(uid)),
                Permission.write(Role.user(uid)),
                Permission.update(Role.user(uid)),
                Permission.delete(Role.user(uid)),
              ],
            );
            // Success: remove from pending sync
            _pendingSyncIds.remove(t.id);
          } catch (_) {
            // Failed to create: keep in pending sync
            _pendingSyncIds.add(t.id);
          }
        } else {
          // Other error: keep in pending sync
          _pendingSyncIds.add(t.id);
        }
      } catch (_) {
        // Network error: keep in pending sync and mark offline
        _pendingSyncIds.add(t.id);
        if (mounted) setState(() => _isOffline = true);
      }
    }
    await _savePendingSyncIds();
  }

  Future<void> _syncPendingToCloud() async {
    if (_pendingSyncIds.isEmpty) return;
    
    final pendingTasks = tasks.where((t) => _pendingSyncIds.contains(t.id)).toList();
    if (pendingTasks.isNotEmpty) {
      await _syncTasksToCloud(pendingTasks);
    }
  }

  Future<void> _deleteRemote(String id) async {
    final db = AppwriteHolder.databases;
    if (db == null || _tasksColId.isEmpty) {
      // No remote; treat as success
      _deletingIds.remove(id);
      _saveDeletingIds();
      return;
    }
    try {
      await db.deleteDocument(
        databaseId: _dbId,
        collectionId: _tasksColId,
        documentId: id,
      );
      // Success: clear pending deletion
      _deletingIds.remove(id);
      _saveDeletingIds();
    } catch (e) {
      // Failure: keep id in _deletingIds so cloud refresh filters it; retry later
      Future.delayed(const Duration(seconds: 3), () {
        if (_deletingIds.contains(id)) {
          _deleteRemote(id); // retry
        }
      });
    }
  }

  // Notifications helpers
  Future<void> _scheduleNotification(Task task) async {
    final reminderTime = task.reminderAt ?? task.dueAt;
    
    print('TasksScreen: Attempting to schedule notification for task: ${task.title}');
    print('  Reminder time: $reminderTime');
    print('  Current time: ${DateTime.now()}');
    print('  Time difference: ${reminderTime.difference(DateTime.now()).inMinutes} minutes');
    
    // Only schedule notifications for future times - no immediate overdue notifications
    if (reminderTime.isBefore(DateTime.now())) {
      print('  Skipping notification - reminder time is in the past');
      return;
    }
    
    print('  Scheduling notification...');
    await NotificationService().schedule(
      task.id.hashCode,
      'Task Reminder',
      task.title.isEmpty ? 'Untitled Task' : task.title,
      reminderTime,
    );
    print('  Notification scheduled successfully');
  }

  Future<void> _scheduleNotificationsForAllTasks() async {
    print('TasksScreen: Scheduling notifications for all loaded tasks');
    
    // First cancel all existing notifications to ensure clean state
    await NotificationService().cancelAll();
    print('TasksScreen: Cancelled all existing notifications');
    
    // Then schedule notifications for current active tasks
    for (final task in tasks) {
      if (!task.isCompleted && task.reminderAt != null) {
        await _scheduleNotification(task);
      }
    }
    print('TasksScreen: Finished scheduling notifications for ${tasks.length} tasks');
  }

  Future<void> _rescheduleNotification(Task task) async {
    await NotificationService().cancel(task.id.hashCode);
    if (!task.isCompleted) {
      await _scheduleNotification(task);
    }
  }

  Future<void> _snoozeTask(Task task, {int minutes = 5}) async {
    // Cancel current notification
    await NotificationService().cancel(task.id.hashCode);
    
    // Schedule new notification for 5 minutes from now
    final snoozeTime = DateTime.now().add(Duration(minutes: minutes));
    await NotificationService().schedule(
      task.id.hashCode,
      'Task Reminder (Snoozed)',
      task.title.isEmpty ? 'Untitled Task' : task.title,
      snoozeTime,
    );
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Task snoozed for $minutes minutes'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showTaskAlarm(Task task) {
    TaskAlarmDialog.show(
      context,
      task,
      onDismiss: () {
        // Just dismiss the alarm
        NotificationService().cancel(task.id.hashCode);
      },
      onSnooze: () {
        _snoozeTask(task);
      },
      onComplete: () {
        _toggleComplete(task, true);
      },
    );
  }

  void _deleteTask(Task task) async {
    final idx = tasks.indexWhere((t) => t.id == task.id);
    if (idx == -1) return;
  final removed = tasks.removeAt(idx);
  _deletingIds.add(removed.id); // mark to avoid re-adding from cloud
  await _saveDeletingIds();
    setState(() {});
    await _persist();
    await NotificationService().cancel(removed.id.hashCode);
  // Best-effort remote delete
  _deleteRemote(removed.id);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Task deleted'),
        duration: const Duration(milliseconds: 1300),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () async {
            setState(() => tasks.insert(idx, removed));
      _deletingIds.remove(removed.id);
            await _saveDeletingIds();
            await _persist();
            if (!removed.isCompleted) {
              await _scheduleNotification(removed);
            }
          },
        ),
      ),
    );
  }

  void _addTask() async {
    final created = await showDialog<Task>(
      context: context,
      builder: (_) => _TaskEditor(task: Task.newTask()),
    );
    if (created != null) {
      setState(() => tasks.add(created));
      
      // Mark as pending sync if offline
      if (_isOffline || AppwriteHolder.databases == null) {
        _pendingSyncIds.add(created.id);
        await _savePendingSyncIds();
      }
      
      await _persist();
      await _scheduleNotification(created);
    }
  }

  void _editTask(Task task) async {
    final updated = await showDialog<Task>(
      context: context,
      builder: (_) => _TaskEditor(task: Task(
        id: task.id,
        title: task.title,
        dueAt: task.dueAt,
        isCompleted: task.isCompleted,
        isStarred: task.isStarred,
        reminderAt: task.reminderAt,
      )),
    );
    if (updated != null) {
      setState(() {
        final i = tasks.indexWhere((t) => t.id == updated.id);
        if (i != -1) tasks[i] = updated;
      });
      
      // Mark as pending sync if offline
      if (_isOffline || AppwriteHolder.databases == null) {
        _pendingSyncIds.add(updated.id);
        await _savePendingSyncIds();
      }
      
      await _persist();
      await _rescheduleNotification(updated);
    }
  }

  void _toggleComplete(Task task, bool? value) async {
    setState(() => task.isCompleted = value ?? false);
    
    // Mark as pending sync if offline
    if (_isOffline || AppwriteHolder.databases == null) {
      _pendingSyncIds.add(task.id);
      await _savePendingSyncIds();
    }
    
    await _persist();
    if (task.isCompleted) {
      await NotificationService().cancel(task.id.hashCode);
    } else {
      await _scheduleNotification(task);
    }
  }

  void _toggleStar(Task task) async {
    setState(() => task.isStarred = !task.isStarred);
    
    // Mark as pending sync if offline
    if (_isOffline || AppwriteHolder.databases == null) {
      _pendingSyncIds.add(task.id);
      await _savePendingSyncIds();
    }
    
    await _persist();
  }

  List<Task> get _active => tasks.where((t) => !t.isCompleted).toList()..sort((a,b)=> a.dueAt.compareTo(b.dueAt));
  List<Task> get _completed => tasks.where((t) => t.isCompleted).toList()..sort((a,b)=> b.dueAt.compareTo(a.dueAt));

  void _showTasksHelp() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('How to manage tasks'),
        content: Text(
          '• Swipe a task left or right to delete (Undo available)\n'
          '• Tap a task to edit details\n'
          '• Tap the star to mark as important (gold)\n'
          '• Check the circle to complete or un-complete\n'
          '• Use the + button to add a new task\n\n'
          'Offline Mode:\n'
          '• Tasks work fully offline ${_isOffline ? '(currently offline)' : '(currently online)'}\n'
          '• Changes sync automatically when online\n'
          '• ${_pendingSyncIds.length} tasks pending sync\n\n'
          'Reminders:\n'
          '• Set custom reminder times for tasks\n'
          '• Get alarm-style notifications at reminder time\n'
          '• Tap the alarm icon on tasks to test reminder\n'
          '• Snooze reminders for 5 minutes if needed',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Got it')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
  final canPop = Navigator.of(context).canPop();
    final dateFmt = DateFormat('EEE, MMM d');
    final timeFmt = DateFormat.jm(); // 12-hour AM/PM

    Widget buildTaskTile(Task task) {
      final TextStyle titleStyle = task.isCompleted
          ? const TextStyle(
              decoration: TextDecoration.lineThrough,
              fontWeight: FontWeight.w600,
              color: Colors.black54,
            )
          : const TextStyle(
              fontWeight: FontWeight.w700,
              color: Colors.black87,
            );
      return Dismissible(
        key: ValueKey(task.id),
        background: Container(
          color: Colors.red.shade100,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: const Icon(Icons.delete_outline, color: Colors.red),
        ),
        secondaryBackground: Container(
          color: Colors.red.shade100,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: const Icon(Icons.delete_outline, color: Colors.red),
        ),
        onDismissed: (_) => _deleteTask(task),
        child: ListTile(
          onTap: () => _editTask(task),
          leading: Checkbox(
            value: task.isCompleted,
            onChanged: (v) => _toggleComplete(task, v),
            shape: const CircleBorder(),
          ),
          title: Text(
            task.title.isEmpty ? 'Untitled' : task.title,
            style: titleStyle,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.reminderAt == null
                    ? '${dateFmt.format(task.dueAt)}\n${timeFmt.format(task.dueAt)}'
                    : '${dateFmt.format(task.dueAt)}\nReminder: ${dateFmt.format(task.reminderAt!)} • ${timeFmt.format(task.reminderAt!)}',
              ),
              if (task.reminderAt != null && !task.isCompleted)
                Row(
                  children: [
                    Icon(
                      Icons.alarm,
                      size: 14,
                      color: task.reminderAt!.isBefore(DateTime.now()) 
                          ? Colors.red.shade600 
                          : Colors.blue.shade600,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      task.reminderAt!.isBefore(DateTime.now()) 
                          ? 'Overdue reminder' 
                          : 'Reminder set',
                      style: TextStyle(
                        fontSize: 12,
                        color: task.reminderAt!.isBefore(DateTime.now()) 
                            ? Colors.red.shade600 
                            : Colors.blue.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              if (_pendingSyncIds.contains(task.id))
                Row(
                  children: [
                    Icon(
                      _isOffline ? Icons.cloud_off : Icons.sync,
                      size: 14,
                      color: _isOffline ? Colors.orange.shade600 : Colors.blue.shade600,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isOffline ? 'Will sync when online' : 'Pending sync',
                      style: TextStyle(
                        fontSize: 12,
                        color: _isOffline ? Colors.orange.shade600 : Colors.blue.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          isThreeLine: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (task.reminderAt != null && !task.isCompleted)
                IconButton(
                  icon: Icon(
                    Icons.alarm_on,
                    color: Colors.orange.shade600,
                    size: 20,
                  ),
                  tooltip: 'Test alarm',
                  onPressed: () => _showTaskAlarm(task),
                ),
              IconButton(
                icon: Icon(
                  task.isStarred ? Icons.star : Icons.star_border,
                  color: task.isStarred ? const Color(0xFFFFD700) : Colors.black38,
                ),
                onPressed: () => _toggleStar(task),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildSection(String title, List<Task> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      final Map<DateTime, List<Task>> grouped = {};
      for (final t in items) {
        final key = DateTime(t.dueAt.year, t.dueAt.month, t.dueAt.day);
        grouped.putIfAbsent(key, () => []).add(t);
      }
      final sortedKeys = grouped.keys.toList()..sort();
      final isCompletedSection = title.isEmpty; // Completed list passes empty title
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final day in sortedKeys) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: _DayChip(label: dateFmt.format(day), muted: isCompletedSection),
            ),
            ...(() {
              final itemsForDay = [...grouped[day]!];
              int flag(DateTime d) => d.hour < 6 ? 1 : 0; // late-night flagged
              itemsForDay.sort((a, b) {
                final fa = flag(a.dueAt);
                final fb = flag(b.dueAt);
                if (fa != fb) return fa - fb; // non-late-night first
                return a.dueAt.compareTo(b.dueAt); // ascending time
              });
              return itemsForDay.map(buildTaskTile).toList();
            }()),
            const Divider(height: 1),
          ]
        ],
      );
    }

    return Scaffold(
      appBar: canPop
          ? AppBar(
              title: const Text('Tasks'),
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              elevation: 0,
              actions: [
                if (_isRefreshing)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.black54),
                    ),
                  ),
                if (_isOffline)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(
                      Icons.cloud_off,
                      color: Colors.orange.shade600,
                      size: 20,
                    ),
                  ),
                if (_pendingSyncIds.isNotEmpty && !_isOffline)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(
                      Icons.sync,
                      color: Colors.blue.shade600,
                      size: 20,
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.info_outline),
                  tooltip: 'How to use',
                  onPressed: _showTasksHelp,
                ),
              ],
            )
          : null,
      backgroundColor: Colors.white,
      floatingActionButton: FloatingActionButton(
        onPressed: _addTask,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // Offline Status Banner
          if (_isOffline || _pendingSyncIds.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: _isOffline ? Colors.orange.shade50 : Colors.blue.shade50,
                border: Border(
                  bottom: BorderSide(
                    color: _isOffline ? Colors.orange.shade200 : Colors.blue.shade200,
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _isOffline ? Icons.cloud_off : Icons.sync,
                    color: _isOffline ? Colors.orange.shade600 : Colors.blue.shade600,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isOffline 
                        ? 'Working offline - ${_pendingSyncIds.length} tasks will sync when online'
                        : '${_pendingSyncIds.length} tasks waiting to sync',
                      style: TextStyle(
                        fontSize: 13,
                        color: _isOffline ? Colors.orange.shade700 : Colors.blue.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (!_isOffline && _pendingSyncIds.isNotEmpty)
                    TextButton(
                      onPressed: _refreshFromCloud,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Sync Now',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blue.shade600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          
          // Main Content
          Expanded(
            child: Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _onRefresh,
                  child: tasks.isEmpty
                      ? LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                                child: Center(
                                  child: (!(_initializing || _isRefreshing))
                                      ? const _EmptyTasks()
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            );
                          },
                        )
                      : ListView(
                          children: [
                            if (_active.isNotEmpty) buildSection('My Tasks', _active),
                            ExpansionTile(
                              initiallyExpanded: false,
                              title: Text('Completed (${_completed.length})'),
                              children: [if (_completed.isNotEmpty) buildSection('', _completed)],
                            ),
                          ],
                        ),
                ),
                if (_isRefreshing || _initializing)
                  Center(
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.check_circle_outline, size: 56, color: Colors.green),
          SizedBox(height: 12),
          Text('No tasks Yet', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          SizedBox(height: 6),
          Text('Add your to-dos and keep track of them.', textAlign: TextAlign.center),
          SizedBox(height: 16),
          Text('✓ Works completely offline', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
          Text('✓ Syncs automatically when online', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}

class _TaskEditor extends StatefulWidget {
  final Task task;
  const _TaskEditor({required this.task});

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

// A vibrant, eye-catching chip used to display the day/date headers.
class _DayChip extends StatelessWidget {
  final String label;
  final bool muted; // when true (e.g., Completed section), use a toned-down style
  const _DayChip({required this.label, this.muted = false});

  @override
  Widget build(BuildContext context) {
    if (muted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF0FDF4), Color(0xFFE0F2FE)], // soft green -> soft blue
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.black12),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      );
    }

    // Vibrant gradient for active sections
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6EE7B7), Color(0xFF3B82F6)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.black87,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _TaskEditorState extends State<_TaskEditor> {
  late TextEditingController _title;
  late DateTime _date;
  late TimeOfDay _time;
  DateTime? _reminderDate; // date component for reminder
  TimeOfDay? _reminderTime; // time component for reminder
  int? _presetIndex; // selected quick preset index

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task.title);
    _date = DateTime(widget.task.dueAt.year, widget.task.dueAt.month, widget.task.dueAt.day);
    _time = TimeOfDay(hour: widget.task.dueAt.hour, minute: widget.task.dueAt.minute);
    if (widget.task.reminderAt != null) {
      final r = widget.task.reminderAt!;
      _reminderDate = DateTime(r.year, r.month, r.day);
      _reminderTime = TimeOfDay(hour: r.hour, minute: r.minute);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
  if (picked != null) setState(() { _date = picked; _presetIndex = null; });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        );
      },
    );
  if (picked != null) setState(() { _time = picked; _presetIndex = null; });
  }

  Future<void> _pickReminderDate() async {
    final now = DateTime.now();
    final initial = _reminderDate ?? _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
  if (picked != null) setState(() { _reminderDate = picked; _presetIndex = null; });
  }

  Future<void> _pickReminderTime() async {
    final initial = _reminderTime ?? _time;
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() { _reminderTime = picked; _presetIndex = null; });
  }

  void _applyPreset(Duration delta, int index) {
    final base = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    final r = base.subtract(delta);
    setState(() {
      _reminderDate = DateTime(r.year, r.month, r.day);
      _reminderTime = TimeOfDay(hour: r.hour, minute: r.minute);
      _presetIndex = index;
    });
  }

  void _save() {
    final dueAt = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    DateTime? reminderAt;
    if (_reminderDate != null && _reminderTime != null) {
      reminderAt = DateTime(
        _reminderDate!.year,
        _reminderDate!.month,
        _reminderDate!.day,
        _reminderTime!.hour,
        _reminderTime!.minute,
      );
    }
    Navigator.of(context).pop(Task(
      id: widget.task.id,
      title: _title.text.trim(),
      dueAt: dueAt,
      isCompleted: widget.task.isCompleted,
      isStarred: widget.task.isStarred,
      reminderAt: reminderAt,
    ));
  }

  @override
  Widget build(BuildContext context) {
  final df = DateFormat('EEE, MMM d');
  final tf = DateFormat.jm();
  final tempDateTime = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
  final reminderTemp = (_reminderDate != null && _reminderTime != null)
    ? DateTime(_reminderDate!.year, _reminderDate!.month, _reminderDate!.day, _reminderTime!.hour, _reminderTime!.minute)
    : null;
    return AlertDialog(
      title: const Text('Task'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(df.format(_date)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.access_time),
                    label: Text(tf.format(tempDateTime)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Reminder', style: Theme.of(context).textTheme.titleMedium),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickReminderDate,
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(reminderTemp != null ? df.format(reminderTemp) : 'Pick date'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickReminderTime,
                    icon: const Icon(Icons.alarm_outlined),
                    label: Text(reminderTemp != null ? tf.format(reminderTemp) : 'Pick time'),
                  ),
                ),
                if (_reminderDate != null || _reminderTime != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Clear',
                    onPressed: () => setState(() { _reminderDate = null; _reminderTime = null; }),
                    icon: const Icon(Icons.close),
                  ),
                ]
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              decoration: InputDecoration(
                labelText: 'Quick reminder',
                labelStyle: TextStyle(color: Colors.deepPurple.shade700, fontWeight: FontWeight.w600),
                prefixIcon: const Icon(Icons.alarm_on_outlined, color: Colors.deepPurple),
                filled: true,
                fillColor: Colors.deepPurple.shade50,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: Colors.deepPurple.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: Colors.deepPurple.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: const BorderSide(color: Colors.deepPurple, width: 2)),
              ),
              value: _presetIndex == 0
                  ? '10m'
                  : _presetIndex == 1
                      ? '30m'
                      : _presetIndex == 3
                          ? '1d'
                          : _presetIndex == 4 && _reminderDate == null && _reminderTime == null
                              ? 'none'
                              : null,
              icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: Colors.deepPurple),
              dropdownColor: Colors.white,
              style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black87),
              items: const <DropdownMenuItem<String?>>[
                DropdownMenuItem<String?>(
                  value: '10m',
                  child: Text('10 min before'),
                ),
                DropdownMenuItem<String?>(
                  value: '30m',
                  child: Text('30 min before'),
                ),
                DropdownMenuItem<String?>(
                  value: '1d',
                  child: Text('1 day before'),
                ),
                DropdownMenuItem<String?>(
                  value: 'none',
                  child: Text('None'),
                ),
              ],
              onChanged: (String? val) {
                if (val == '10m') {
                  _applyPreset(const Duration(minutes: 10), 0);
                } else if (val == '30m') {
                  _applyPreset(const Duration(minutes: 30), 1);
                } else if (val == '1d') {
                  _applyPreset(const Duration(days: 1), 3);
                } else if (val == 'none') {
                  setState(() {
                    _reminderDate = null;
                    _reminderTime = null;
                    _presetIndex = 4;
                  });
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
