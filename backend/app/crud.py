from sqlalchemy import func, select
from sqlalchemy.orm import Session

from . import models, schemas


def create_task(db: Session, task_in: schemas.TaskCreate) -> models.Task:
    max_order = db.scalar(
        select(func.max(models.Task.sort_order)).where(models.Task.status == task_in.status)
    )
    next_order = (max_order or 0) + 1
    task = models.Task(
        title=task_in.title,
        description=task_in.description,
        status=task_in.status,
        priority=task_in.priority,
        sort_order=next_order,
    )
    db.add(task)
    db.commit()
    db.refresh(task)
    return task


def list_tasks(db: Session) -> list[models.Task]:
    return db.scalars(select(models.Task).order_by(models.Task.sort_order.asc(), models.Task.created_at.desc())).all()


def get_task_by_id(db: Session, task_id: int):
    return db.get(models.Task, task_id)


def find_task_by_title(db: Session, title_keyword: str):
    query = select(models.Task).where(models.Task.title.contains(title_keyword))
    return db.scalars(query.order_by(models.Task.created_at.desc())).first()


def update_task(db: Session, task: models.Task, task_in: schemas.TaskUpdate) -> models.Task:
    updates = task_in.model_dump(exclude_unset=True)
    if "status" in updates and "sort_order" not in updates and updates["status"] != task.status:
        max_order = db.scalar(
            select(func.max(models.Task.sort_order)).where(models.Task.status == updates["status"])
        )
        updates["sort_order"] = (max_order or 0) + 1
    for key, value in updates.items():
        setattr(task, key, value)
    db.add(task)
    db.commit()
    db.refresh(task)
    return task


def delete_task(db: Session, task: models.Task) -> None:
    db.delete(task)
    db.commit()


def reorder_tasks(db: Session, status: models.TaskStatus, task_ids: list[int]) -> list[models.Task]:
    if not task_ids:
        return []
    tasks = db.scalars(
        select(models.Task).where(models.Task.id.in_(task_ids), models.Task.status == status)
    ).all()
    task_map = {task.id: task for task in tasks}
    for idx, task_id in enumerate(task_ids):
        task = task_map.get(task_id)
        if task is not None:
            task.sort_order = idx + 1
            db.add(task)
    db.commit()
    return tasks
