# TaskAgent

一个「Agent 协作任务管理」示例项目：左侧是聊天面板（SSE 流式回复），右侧是任务看板（实时同步、可编辑、可排序）。  
目标是演示“通过自然语言驱动任务系统”的完整闭环：创建任务 -> 状态流转 -> 实时广播 -> 前端可视化。

## 项目简介

TaskAgent 由后端 API + Flutter 客户端组成，核心场景：

- 用户在聊天区输入指令（如“创建高优先级任务：修复登录 bug”）
- 后端 Mock Agent 解析意图并调用真实任务 CRUD
- 任务变更通过 WebSocket 广播
- 前端看板自动刷新并展示任务卡片

此外，任务支持排序、编辑、删除，支持“引用任务到聊天输入框”继续对话操作。

## 技术选型与理由

### 后端

- `FastAPI`
  - 异步友好，路由与数据校验开发效率高
  - 原生支持 SSE/WebSocket 场景，适合实时协作类应用
- `SQLAlchemy`
  - ORM 便于快速定义任务模型与 CRUD 逻辑
  - 后续替换数据库（SQLite -> MySQL/PostgreSQL）成本较低
- `Pydantic`
  - 请求/响应模型强约束，减少前后端字段不一致问题
- `SQLite`（`backend/tasks.db`）
  - 零部署，适合本地开发与演示

### 客户端

- `Flutter`
  - 一套代码可扩展到 Web/桌面/移动端
  - UI 迭代快，适合看板+聊天混合布局
- `http`
  - 对接 REST/SSE 的简单网络请求
- `web_socket_channel`
  - 处理 WebSocket 实时事件

## 架构说明

### 模块划分

- `backend/app/main.py`
  - REST API（`/tasks`、`/chat`、`/tasks/reorder`）
  - WebSocket 入口（`/ws`）
- `backend/app/agent.py`
  - Mock Agent 意图匹配与工具调用编排
- `backend/app/crud.py`
  - 任务数据操作（创建、更新、删除、排序）
- `flutter_app/lib/main.dart`
  - 页面布局、聊天流式渲染、任务状态管理
- `flutter_app/lib/widgets/task_board.dart`
  - 看板与任务卡片展示、排序、引用操作

### 数据流

1. 用户输入聊天消息 -> `POST /chat`  
2. 后端 Agent 识别意图 -> 调用 CRUD -> SSE 返回过程与结果  
3. 后端广播任务变更（WebSocket）  
4. 前端收到事件后刷新任务列表

## 启动步骤

### 1) 启动后端

```powershell
cd <前缀>\agent-task-collab-app\backend
pip install -r requirements.txt
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
```

接口文档：`http://127.0.0.1:8000/docs`

### 2) 启动 Flutter 客户端

```powershell
cd <前缀>\agent-task-collab-app\flutter_app
flutter pub get
flutter run -d chrome
```

### 3) 快速验证

- 在聊天输入：`创建高优先级任务：修复登录bug`
- 观察：
  - 聊天区返回创建结果
  - 右侧看板出现新任务卡片

## 已完成功能清单

- [x] 任务 CRUD API：创建/查询/更新/删除
- [x] 任务字段：`title` / `description` / `status` / `priority` / `created_at`
- [x] 创建时间统一为北京时间返回
- [x] Agent 聊天接口（SSE 流式）
- [x] Mock Agent 工具调用（创建、列出、完成任务）
- [x] 支持询问任务创建时间（如“444这个任务什么时候创建的”）
- [x] WebSocket 实时广播与前端自动刷新
- [x] 任务看板卡片展示与美化
- [x] 看板内拖拽排序（持久化到后端 `sort_order`）
- [x] 卡片编辑/删除/状态变更
- [x] 点击任务引用到聊天 + 卡片“添加到聊天”按钮
- [x] 聊天区一问一答渲染与工具过程提示


