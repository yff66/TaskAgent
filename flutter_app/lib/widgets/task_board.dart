import "package:flutter/material.dart";

import "../models/task_item.dart";

typedef OnTaskMove = Future<void> Function(TaskItem task, String toStatus);
typedef OnTaskDelete = Future<void> Function(TaskItem task);
typedef OnTaskEdit = Future<void> Function(TaskItem task);
typedef OnTaskReorder = Future<void> Function(String status, List<int> orderedTaskIds);
typedef OnTaskReference = void Function(TaskItem task);

class TaskBoard extends StatelessWidget {
  const TaskBoard({
    super.key,
    required this.tasks,
    required this.onMove,
    required this.onDelete,
    required this.onEdit,
    required this.onReorder,
    required this.onReference,
  });

  final List<TaskItem> tasks;
  final OnTaskMove onMove;
  final OnTaskDelete onDelete;
  final OnTaskEdit onEdit;
  final OnTaskReorder onReorder;
  final OnTaskReference onReference;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatusColumn(
          title: "Todo",
          status: "todo",
          tasks: tasks.where((t) => t.status == "todo").toList(),
          onMove: onMove,
          onDelete: onDelete,
          onEdit: onEdit,
          onReorder: onReorder,
          onReference: onReference,
        ),
        _StatusColumn(
          title: "In Progress",
          status: "in_progress",
          tasks: tasks.where((t) => t.status == "in_progress").toList(),
          onMove: onMove,
          onDelete: onDelete,
          onEdit: onEdit,
          onReorder: onReorder,
          onReference: onReference,
        ),
        _StatusColumn(
          title: "Done",
          status: "done",
          tasks: tasks.where((t) => t.status == "done").toList(),
          onMove: onMove,
          onDelete: onDelete,
          onEdit: onEdit,
          onReorder: onReorder,
          onReference: onReference,
        ),
      ],
    );
  }
}

class _StatusColumn extends StatefulWidget {
  const _StatusColumn({
    required this.title,
    required this.status,
    required this.tasks,
    required this.onMove,
    required this.onDelete,
    required this.onEdit,
    required this.onReorder,
    required this.onReference,
  });

  final String title;
  final String status;
  final List<TaskItem> tasks;
  final OnTaskMove onMove;
  final OnTaskDelete onDelete;
  final OnTaskEdit onEdit;
  final OnTaskReorder onReorder;
  final OnTaskReference onReference;

  @override
  State<_StatusColumn> createState() => _StatusColumnState();
}

class _StatusColumnState extends State<_StatusColumn> {
  late List<TaskItem> orderedTasks;

  @override
  void initState() {
    super.initState();
    orderedTasks = [...widget.tasks]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  @override
  void didUpdateWidget(covariant _StatusColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) {
      orderedTasks = [...widget.tasks]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(8),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: orderedTasks.length,
                  onReorder: (oldIndex, newIndex) async {
                    setState(() {
                      if (oldIndex < newIndex) {
                        newIndex -= 1;
                      }
                      final item = orderedTasks.removeAt(oldIndex);
                      orderedTasks.insert(newIndex, item);
                    });
                    await widget.onReorder(widget.status, orderedTasks.map((e) => e.id).toList());
                  },
                  itemBuilder: (context, index) {
                    final task = orderedTasks[index];
                    return ReorderableDragStartListener(
                      key: ValueKey("task-${task.id}"),
                      index: index,
                      child: _TaskCard(
                        task: task,
                        onMove: widget.onMove,
                        onDelete: widget.onDelete,
                        onEdit: widget.onEdit,
                        onReference: widget.onReference,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onMove,
    required this.onDelete,
    required this.onEdit,
    required this.onReference,
  });

  final TaskItem task;
  final OnTaskMove onMove;
  final OnTaskDelete onDelete;
  final OnTaskEdit onEdit;
  final OnTaskReference onReference;

  String _formatDateTime(DateTime time) {
    String two(int v) => v.toString().padLeft(2, "0");
    return "${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}";
  }

  Color _priorityColor(BuildContext context, String priority) {
    switch (priority) {
      case "high":
        return Colors.red.shade100;
      case "low":
        return Colors.green.shade100;
      default:
        return Colors.orange.shade100;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => onReference(task),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        task.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == "delete") {
                      await onDelete(task);
                    } else if (value == "edit") {
                      await onEdit(task);
                    } else {
                      await onMove(task, value);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: "edit", child: Text("编辑")),
                    PopupMenuDivider(),
                    PopupMenuItem(value: "todo", child: Text("移动到 Todo")),
                    PopupMenuItem(value: "in_progress", child: Text("移动到 In Progress")),
                    PopupMenuItem(value: "done", child: Text("移动到 Done")),
                    PopupMenuDivider(),
                    PopupMenuItem(value: "delete", child: Text("删除")),
                  ],
                ),
                IconButton(
                  onPressed: () => onReference(task),
                  tooltip: "添加到聊天",
                  icon: const Icon(Icons.add_comment_outlined),
                ),
              ],
            ),
            if (task.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                task.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _priorityColor(context, task.priority),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text("优先级: ${task.priority}"),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blueGrey.shade50,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text("状态: ${task.status}"),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "创建时间: ${_formatDateTime(task.createdAt.toLocal())}",
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.blueGrey),
            ),
          ],
        ),
      ),
    );
  }
}
