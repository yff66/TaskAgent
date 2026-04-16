class TaskItem {
  TaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.sortOrder,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String description;
  final String status;
  final String priority;
  final int sortOrder;
  final DateTime createdAt;

  TaskItem copyWith({
    String? title,
    String? description,
    String? status,
    String? priority,
    int? sortOrder,
  }) {
    return TaskItem(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt,
    );
  }

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: json["id"] as int,
      title: json["title"] as String? ?? "",
      description: json["description"] as String? ?? "",
      status: json["status"] as String? ?? "todo",
      priority: json["priority"] as String? ?? "medium",
      sortOrder: json["sort_order"] as int? ?? 0,
      createdAt: DateTime.parse(json["created_at"] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "title": title,
      "description": description,
      "status": status,
      "priority": priority,
      "sort_order": sortOrder,
      "created_at": createdAt.toIso8601String(),
    };
  }
}
