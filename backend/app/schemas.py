from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict

from .models import TaskPriority, TaskStatus


class TaskBase(BaseModel):
    title: str
    description: Optional[str] = ""
    status: TaskStatus = TaskStatus.todo
    priority: TaskPriority = TaskPriority.medium
    sort_order: int = 0


class TaskCreate(TaskBase):
    pass


class TaskUpdate(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    status: Optional[TaskStatus] = None
    priority: Optional[TaskPriority] = None
    sort_order: Optional[int] = None


class TaskOut(TaskBase):
    id: int
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class ChatRequest(BaseModel):
    message: str


class TaskReorderRequest(BaseModel):
    status: TaskStatus
    task_ids: list[int]
