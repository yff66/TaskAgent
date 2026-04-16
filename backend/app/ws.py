import asyncio
import json

from fastapi import WebSocket


class ConnectionManager:
    def __init__(self):
        self.active_connections: list[WebSocket] = []
        self._lock = asyncio.Lock()

    async def connect(self, websocket: WebSocket):
        await websocket.accept()
        async with self._lock:
            self.active_connections.append(websocket)

    async def disconnect(self, websocket: WebSocket):
        async with self._lock:
            if websocket in self.active_connections:
                self.active_connections.remove(websocket)

    async def broadcast(self, event_type: str, payload: dict):
        message = json.dumps({"event": event_type, "data": payload}, ensure_ascii=False)
        async with self._lock:
            stale = []
            for connection in self.active_connections:
                try:
                    await connection.send_text(message)
                except Exception:
                    stale.append(connection)
            for dead in stale:
                self.active_connections.remove(dead)


manager = ConnectionManager()
