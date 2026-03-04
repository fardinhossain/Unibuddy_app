import 'dart:convert';

class Task {
  final String id;
  String title;
  DateTime dueAt; // Local time
  bool isCompleted;
  bool isStarred;
  DateTime? reminderAt; // Optional custom reminder time

  Task({
    required this.id,
    required this.title,
    required this.dueAt,
    this.isCompleted = false,
    this.isStarred = false,
    this.reminderAt,
  });

  factory Task.newTask() {
    final now = DateTime.now();
    return Task(
      id: now.microsecondsSinceEpoch.toString(),
      title: '',
      dueAt: DateTime(now.year, now.month, now.day, now.hour, 0),
      reminderAt: null,
    );
  }

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        dueAt: DateTime.parse(json['dueAt'] as String),
        isCompleted: json['isCompleted'] as bool? ?? false,
        isStarred: json['isStarred'] as bool? ?? false,
        reminderAt: json['reminderAt'] != null && (json['reminderAt'] as String).isNotEmpty
            ? DateTime.parse(json['reminderAt'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'dueAt': dueAt.toIso8601String(),
        'isCompleted': isCompleted,
        'isStarred': isStarred,
        'reminderAt': reminderAt?.toIso8601String(),
      };

  static String encodeList(List<Task> tasks) => jsonEncode(tasks.map((t) => t.toJson()).toList());
  static List<Task> decodeList(String raw) {
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Task.fromJson(e as Map<String, dynamic>)).toList();
  }
}
