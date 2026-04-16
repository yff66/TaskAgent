import "dart:convert";

import "package:http/http.dart" as http;

import "../models/task_item.dart";

class ApiService {
  ApiService({required this.baseUrl});

  final String baseUrl;

  Future<List<TaskItem>> listTasks() async {
    final response = await http.get(Uri.parse("$baseUrl/tasks"));
    final data = jsonDecode(response.body) as List<dynamic>;
    return data.map((e) => TaskItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<TaskItem> createTask({
    required String title,
    required String description,
    required String priority,
    String status = "todo",
  }) async {
    final response = await http.post(
      Uri.parse("$baseUrl/tasks"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "title": title,
        "description": description,
        "priority": priority,
        "status": status,
      }),
    );
    return TaskItem.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<TaskItem> updateTask(int id, Map<String, dynamic> patch) async {
    final response = await http.patch(
      Uri.parse("$baseUrl/tasks/$id"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode(patch),
    );
    return TaskItem.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteTask(int id) async {
    await http.delete(Uri.parse("$baseUrl/tasks/$id"));
  }

  Future<void> reorderTasks({required String status, required List<int> taskIds}) async {
    await http.post(
      Uri.parse("$baseUrl/tasks/reorder"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"status": status, "task_ids": taskIds}),
    );
  }

  Stream<Map<String, dynamic>> chat(String message) async* {
    final request = http.Request("POST", Uri.parse("$baseUrl/chat"));
    request.headers["Content-Type"] = "application/json";
    request.body = jsonEncode({"message": message});

    final streamed = await request.send();
    final lines = streamed.stream.transform(utf8.decoder).transform(const LineSplitter());

    String? currentEvent;
    await for (final line in lines) {
      if (line.startsWith("event: ")) {
        currentEvent = line.substring("event: ".length).trim();
      } else if (line.startsWith("data: ")) {
        final body = line.substring("data: ".length);
        final payload = jsonDecode(body) as Map<String, dynamic>;
        yield {"event": currentEvent ?? "message", "data": payload};
      }
    }
  }
}
