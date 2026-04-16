from sqlalchemy import select
from sqlalchemy.orm import Session

from . import models, schemas


def create_task(db: Session, task_in: schemas.TaskCreate) -> models.Task:
    task = models.Task(
        title=task_in.title,
        description=task_in.description,
        status=task_in.status,
        priority=task_in.priority,
    )
    db.add(task)
    db.commit()
    db.refresh(task)
    return task


def list_tasks(db: Session) -> list[models.Task]:
    return db.scalars(select(models.Task).order_by(models.Task.created_at.desc())).all()


def get_task_by_id(db: Session, task_id: int):
    return db.get(models.Task, task_id)


def find_task_by_title(db: Session, title_keyword: str):
    query = select(models.Task).where(models.Task.title.contains(title_keyword))
    return db.scalars(query.order_by(models.Task.created_at.desc())).first()


def update_task(db: Session, task: models.Task, task_in: schemas.TaskUpdate) -> models.Task:
    updates = task_in.model_dump(exclude_unset=True)
    for key, value in updates.items():
        setattr(task, key, value)
    db.add(task)
    db.commit()
    db.refresh(task)
    return task


def delete_task(db: Session, task: models.Task) -> None:
    db.delete(task)
    db.commit()
