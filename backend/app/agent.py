import json
import re
from datetime import datetime, timezone
from typing import AsyncGenerator, Awaitable, Callable
from zoneinfo import ZoneInfo

from sqlalchemy.orm import Session

from . import crud, schemas
from .models import TaskPriority, TaskStatus


def _sse(event: str, data: dict) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


def _parse_priority(message: str) -> TaskPriority:
    if "高优先级" in message or "high" in message.lower():
        return TaskPriority.high
    if "低优先级" in message or "low" in message.lower():
        return TaskPriority.low
    return TaskPriority.medium


def _extract_after_keyword(message: str, keyword: str) -> str:
    idx = message.find(keyword)
    if idx == -1:
        return ""
    text = message[idx + len(keyword) :].strip()
    text = text.lstrip(":：").strip()
    return text


def _format_beijing_time(dt: datetime) -> str:
    bj_tz = ZoneInfo("Asia/Shanghai")
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    bj = dt.astimezone(bj_tz)
    return bj.strftime("%Y-%m-%d %H:%M:%S")


TaskChangeHook = Callable[[str, object], Awaitable[None]]


async def run_agent_stream(
    message: str,
    db: Session,
    on_task_change: TaskChangeHook | None = None,
) -> AsyncGenerator[str, None]:
    normalized = message.strip()

    if "创建任务" in normalized or normalized.startswith("创建"):
        title = _extract_after_keyword(normalized, "创建任务")
        if not title:
            title = _extract_after_keyword(normalized, "创建")
        if not title:
            title = f"未命名任务 {datetime.now().strftime('%H:%M:%S')}"

        priority = _parse_priority(normalized)
        yield _sse("tool", {"message": "Agent 正在创建任务..."})
        task = crud.create_task(
            db,
            schemas.TaskCreate(
                title=title,
                description="来自 Agent 聊天创建",
                priority=priority,
                status=TaskStatus.todo,
            ),
        )
        if on_task_change:
            await on_task_change("task_created", task)
        yield _sse(
            "tool_result",
            {"message": f"任务已创建：{task.title}", "task_id": task.id},
        )
        yield _sse("done", {"message": f"已创建任务：{task.title}"})
        return

    if "列出任务" in normalized or "查看任务" in normalized:
        yield _sse("tool", {"message": "Agent 正在查询任务..."})
        tasks = crud.list_tasks(db)
        if not tasks:
            yield _sse("done", {"message": "当前没有任务。"})
            return
        lines = [f"- {t.title} [{t.status.value}/{t.priority.value}]" for t in tasks]
        yield _sse("done", {"message": "当前任务：\n" + "\n".join(lines)})
        return

    if "完成任务" in normalized:
        target = _extract_after_keyword(normalized, "完成任务")
        if not target:
            match = re.search(r"完成任务[:：]?\s*(.+)$", normalized)
            target = match.group(1).strip() if match else ""
        yield _sse("tool", {"message": "Agent 正在更新任务状态..."})
        task = crud.find_task_by_title(db, target) if target else None
        if not task:
            yield _sse("done", {"message": "没有找到要完成的任务。"})
            return
        task = crud.update_task(db, task, schemas.TaskUpdate(status=TaskStatus.done))
        if on_task_change:
            await on_task_change("task_updated", task)
        yield _sse("tool_result", {"message": f"任务已完成：{task.title}", "task_id": task.id})
        yield _sse("done", {"message": f"已将“{task.title}”标记为完成。"})
        return

    if "创建时间" in normalized or ("什么时候创建" in normalized and "任务" in normalized):
        yield _sse("tool", {"message": "Agent 正在查询任务创建时间..."})
        task = None

        # 支持「[任务#12]」和「任务12」
        id_match = re.search(r"(?:任务#?|#)\s*(\d+)", normalized)
        if id_match:
            task = crud.get_task_by_id(db, int(id_match.group(1)))

        # 支持「444这个任务什么时候创建的」
        if task is None:
            leading_number = re.search(r"^\s*(\d+)\s*(?:这个)?任务", normalized)
            if leading_number:
                task = crud.get_task_by_id(db, int(leading_number.group(1)))

        # 回退到标题模糊查找
        if task is None:
            title_match = re.search(r"(.+?)(?:这个)?任务.*(?:创建时间|什么时候创建)", normalized)
            if title_match:
                keyword = title_match.group(1).strip(" ：:，,。")
                if keyword:
                    task = crud.find_task_by_title(db, keyword)

        if not task:
            yield _sse("done", {"message": "没有找到对应任务，试试用“任务#ID 创建时间”提问。"})
            return

        created_at_text = _format_beijing_time(task.created_at)
        yield _sse("done", {"message": f"任务「{task.title}」创建于北京时间 {created_at_text}。"})
        return

    mock_reply = "我是 Mock Agent：我可以帮你创建任务、列出任务、完成任务。"
    for chunk in [mock_reply[:14], mock_reply[14:]]:
        yield _sse("chunk", {"text": chunk})
    yield _sse("done", {"message": mock_reply})
