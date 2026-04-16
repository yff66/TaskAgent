from fastapi import Depends, FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from datetime import timezone
from sqlalchemy import text
from sqlalchemy.orm import Session
from zoneinfo import ZoneInfo

from . import crud, models, schemas
from .agent import run_agent_stream
from .database import Base, engine, get_db
from .ws import manager

app = FastAPI(title="Agent Task Manager API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

Base.metadata.create_all(bind=engine)


def ensure_task_created_at_column() -> None:
    # Keep existing sqlite databases compatible when the column is introduced later.
    with engine.begin() as conn:
        cols = conn.execute(text("PRAGMA table_info(tasks)")).mappings().all()
        col_names = {c["name"] for c in cols}
        if "created_at" not in col_names:
            conn.execute(
                text(
                    "ALTER TABLE tasks "
                    "ADD COLUMN created_at DATETIME DEFAULT CURRENT_TIMESTAMP NOT NULL"
                )
            )


ensure_task_created_at_column()


def ensure_task_sort_order_column() -> None:
    with engine.begin() as conn:
        cols = conn.execute(text("PRAGMA table_info(tasks)")).mappings().all()
        col_names = {c["name"] for c in cols}
        if "sort_order" not in col_names:
            conn.execute(text("ALTER TABLE tasks ADD COLUMN sort_order INTEGER DEFAULT 0 NOT NULL"))
        conn.execute(
            text(
                "UPDATE tasks SET sort_order = id "
                "WHERE sort_order IS NULL OR sort_order = 0"
            )
        )


ensure_task_sort_order_column()


def to_beijing_time(dt):
    bj_tz = ZoneInfo("Asia/Shanghai")
    if dt.tzinfo is None:
        # Historical sqlite records are naive; treat them as UTC then convert to Beijing.
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(bj_tz)


def task_to_dict(task: models.Task) -> dict:
    return {
        "id": task.id,
        "title": task.title,
        "description": task.description,
        "status": task.status.value,
        "priority": task.priority.value,
        "sort_order": task.sort_order,
        "created_at": to_beijing_time(task.created_at).isoformat(),
    }


@app.post("/tasks", response_model=schemas.TaskOut)
async def create_task(task_in: schemas.TaskCreate, db: Session = Depends(get_db)):
    task = crud.create_task(db, task_in)
    await manager.broadcast("task_created", task_to_dict(task))
    return task


@app.get("/tasks", response_model=list[schemas.TaskOut])
def list_tasks(db: Session = Depends(get_db)):
    return crud.list_tasks(db)


@app.patch("/tasks/{task_id}", response_model=schemas.TaskOut)
async def update_task(task_id: int, task_in: schemas.TaskUpdate, db: Session = Depends(get_db)):
    task = crud.get_task_by_id(db, task_id)
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")
    task = crud.update_task(db, task, task_in)
    await manager.broadcast("task_updated", task_to_dict(task))
    return task


@app.delete("/tasks/{task_id}")
async def delete_task(task_id: int, db: Session = Depends(get_db)):
    task = crud.get_task_by_id(db, task_id)
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")
    payload = task_to_dict(task)
    crud.delete_task(db, task)
    await manager.broadcast("task_deleted", payload)
    return {"ok": True}


@app.post("/tasks/reorder")
async def reorder_tasks(reorder_in: schemas.TaskReorderRequest, db: Session = Depends(get_db)):
    crud.reorder_tasks(db, reorder_in.status, reorder_in.task_ids)
    tasks = [task_to_dict(t) for t in crud.list_tasks(db)]
    await manager.broadcast("tasks_sync", {"tasks": tasks})
    return {"ok": True}


@app.post("/chat")
async def chat_stream(chat_in: schemas.ChatRequest, db: Session = Depends(get_db)):
    async def event_generator():
        async def _broadcast_task_change(event_type: str, task: models.Task):
            await manager.broadcast(event_type, task_to_dict(task))

        before_ids = {t.id for t in crud.list_tasks(db)}
        async for event in run_agent_stream(chat_in.message, db, on_task_change=_broadcast_task_change):
            yield event

        # If agent changed task data, broadcast full list for consistency.
        after_ids = {t.id for t in crud.list_tasks(db)}
        if before_ids != after_ids or any(k in chat_in.message for k in ["创建任务", "完成任务"]):
            tasks = [task_to_dict(t) for t in crud.list_tasks(db)]
            await manager.broadcast("tasks_sync", {"tasks": tasks})

    return StreamingResponse(event_generator(), media_type="text/event-stream")


@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        await manager.disconnect(websocket)
