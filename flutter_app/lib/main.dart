import "dart:async";

import "package:flutter/material.dart";

import "models/task_item.dart";
import "services/api_service.dart";
import "services/ws_service.dart";
import "widgets/task_board.dart";

const baseUrl = "http://127.0.0.1:8000";
const wsUrl = "ws://127.0.0.1:8000/ws";

void main() {
  runApp(const TaskCollabApp());
}

class TaskCollabApp extends StatelessWidget {
  const TaskCollabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Agent Task Manager",
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final api = ApiService(baseUrl: baseUrl);
  final ws = WsService(url: wsUrl);
  final messageController = TextEditingController();
  final chatScrollController = ScrollController();
  final taskTitleController = TextEditingController();
  final taskDescriptionController = TextEditingController();
  final List<_ChatMessage> chatMessages = [];

  List<TaskItem> tasks = [];
  String selectedPriority = "medium";
  String? toolStatus;
  bool isSendingChat = false;
  Timer? pingTimer;
  Timer? wsReconnectTimer;
  StreamSubscription<Map<String, dynamic>>? wsSubscription;

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!chatScrollController.hasClients) return;
      chatScrollController.animateTo(
        chatScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _refreshTasks();
    _bindWebSocket();
  }

  Future<void> _refreshTasks() async {
    final fresh = await api.listTasks();
    setState(() => tasks = fresh);
  }

  void _bindWebSocket() {
    wsSubscription?.cancel();
    pingTimer?.cancel();
    wsSubscription = ws.connect().listen((event) {
      final type = event["event"] as String?;
      if (type == "task_created" || type == "task_updated" || type == "task_deleted" || type == "tasks_sync") {
        _refreshTasks();
      }
    }, onError: (_) {
      _scheduleReconnect();
    }, onDone: () {
      _scheduleReconnect();
    });
    pingTimer = Timer.periodic(const Duration(seconds: 20), (_) => ws.keepAlive());
  }

  void _scheduleReconnect() {
    wsReconnectTimer?.cancel();
    wsReconnectTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      _bindWebSocket();
    });
  }

  Future<void> _sendChat() async {
    final text = messageController.text.trim();
    if (text.isEmpty || isSendingChat) return;

    final agentIndex = chatMessages.length + 1;
    final buffer = StringBuffer();
    setState(() {
      isSendingChat = true;
      toolStatus = null;
      chatMessages.add(_ChatMessage(role: "你", content: text));
      chatMessages.add(const _ChatMessage(role: "Agent", content: ""));
      messageController.clear();
    });
    _scrollChatToBottom();

    try {
      await for (final event in api.chat(text)) {
        final type = event["event"] as String;
        final data = event["data"] as Map<String, dynamic>;
        if (type == "tool") {
          setState(() => toolStatus = data["message"]?.toString());
        } else if (type == "chunk") {
          buffer.write(data["text"]?.toString() ?? "");
          setState(() {
            chatMessages[agentIndex] = _ChatMessage(role: "Agent", content: buffer.toString());
          });
          _scrollChatToBottom();
        } else if (type == "tool_result") {
          setState(() => toolStatus = data["message"]?.toString());
        } else if (type == "done") {
          final message = data["message"]?.toString() ?? buffer.toString();
          setState(() {
            chatMessages[agentIndex] = _ChatMessage(role: "Agent", content: message);
            toolStatus = null;
          });
          _scrollChatToBottom();
        }
      }
    } finally {
      if (mounted) {
        setState(() => isSendingChat = false);
        await _refreshTasks();
      }
    }
  }

  Future<void> _createTaskFromPanel() async {
    final title = taskTitleController.text.trim();
    if (title.isEmpty) return;
    await api.createTask(
      title: title,
      description: taskDescriptionController.text.trim(),
      priority: selectedPriority,
    );
    taskTitleController.clear();
    taskDescriptionController.clear();
    await _refreshTasks();
  }

  Future<void> _moveTask(TaskItem task, String toStatus) async {
    if (task.status == toStatus) return;
    await api.updateTask(task.id, {"status": toStatus});
    await _refreshTasks();
  }

  Future<void> _reorderTasks(String status, List<int> orderedTaskIds) async {
    await api.reorderTasks(status: status, taskIds: orderedTaskIds);
    await _refreshTasks();
  }

  Future<void> _deleteTask(TaskItem task) async {
    await api.deleteTask(task.id);
    await _refreshTasks();
  }

  void _quoteTaskToChat(TaskItem task) {
    final quoted = "[任务#${task.id}] ${task.title}";
    final existing = messageController.text.trim();
    final nextText = existing.isEmpty ? "请处理：$quoted" : "$existing\n引用：$quoted";
    setState(() => messageController.text = nextText);
    messageController.selection = TextSelection.fromPosition(
      TextPosition(offset: messageController.text.length),
    );
  }

  Future<void> _editTask(TaskItem task) async {
    final titleController = TextEditingController(text: task.title);
    final descController = TextEditingController(text: task.description);
    String statusValue = task.status;
    String priorityValue = task.priority;

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("编辑任务"),
          content: StatefulBuilder(
            builder: (context, setModalState) {
              return SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: "任务标题"),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descController,
                      decoration: const InputDecoration(labelText: "描述"),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: statusValue,
                      items: const [
                        DropdownMenuItem(value: "todo", child: Text("todo")),
                        DropdownMenuItem(value: "in_progress", child: Text("in_progress")),
                        DropdownMenuItem(value: "done", child: Text("done")),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setModalState(() => statusValue = value);
                        }
                      },
                      decoration: const InputDecoration(labelText: "状态"),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: priorityValue,
                      items: const [
                        DropdownMenuItem(value: "high", child: Text("high")),
                        DropdownMenuItem(value: "medium", child: Text("medium")),
                        DropdownMenuItem(value: "low", child: Text("low")),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setModalState(() => priorityValue = value);
                        }
                      },
                      decoration: const InputDecoration(labelText: "优先级"),
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("取消")),
            ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text("保存")),
          ],
        );
      },
    );

    if (shouldSave != true) {
      titleController.dispose();
      descController.dispose();
      return;
    }

    await api.updateTask(task.id, {
      "title": titleController.text.trim(),
      "description": descController.text.trim(),
      "status": statusValue,
      "priority": priorityValue,
    });
    titleController.dispose();
    descController.dispose();
    await _refreshTasks();
  }

  @override
  void dispose() {
    pingTimer?.cancel();
    wsReconnectTimer?.cancel();
    wsSubscription?.cancel();
    ws.dispose();
    messageController.dispose();
    chatScrollController.dispose();
    taskTitleController.dispose();
    taskDescriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Agent 协作任务管理")),
      body: Row(
        children: [
          SizedBox(
            width: 380,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Expanded(
                    child: Card(
                      child: ListView.builder(
                        controller: chatScrollController,
                        itemCount: chatMessages.length,
                        itemBuilder: (context, index) {
                          final item = chatMessages[index];
                          final isUser = item.role == "你";
                          return Align(
                            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              constraints: const BoxConstraints(maxWidth: 280),
                              decoration: BoxDecoration(
                                color: isUser ? Colors.blue.shade50 : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text("${item.role}: ${item.content}"),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (toolStatus != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 6, bottom: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        toolStatus!,
                        style: const TextStyle(color: Colors.blueGrey),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: messageController,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendChat(),
                          decoration: const InputDecoration(hintText: "例如：创建高优先级任务：修复登录bug"),
                        ),
                      ),
                      IconButton(
                        onPressed: isSendingChat ? null : _sendChat,
                        icon: isSendingChat
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.send),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: taskTitleController,
                          decoration: const InputDecoration(labelText: "任务标题"),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: taskDescriptionController,
                          decoration: const InputDecoration(labelText: "描述"),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: selectedPriority,
                        items: const [
                          DropdownMenuItem(value: "high", child: Text("high")),
                          DropdownMenuItem(value: "medium", child: Text("medium")),
                          DropdownMenuItem(value: "low", child: Text("low")),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => selectedPriority = value);
                        },
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(onPressed: _createTaskFromPanel, child: const Text("新建")),
                    ],
                  ),
                ),
                Expanded(
                  child: TaskBoard(
                    tasks: tasks,
                    onMove: _moveTask,
                    onDelete: _deleteTask,
                    onEdit: _editTask,
                    onReorder: _reorderTasks,
                    onReference: _quoteTaskToChat,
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

class _ChatMessage {
  const _ChatMessage({required this.role, required this.content});

  final String role;
  final String content;
}
