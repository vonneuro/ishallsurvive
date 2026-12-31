"""Isolated real vonNeuro Messenger API for the Godot connection integration test.

Uses a temporary database/output directory, never the user's vonNeuro Messenger instance.
Run with a Python environment containing vonNeuro Messenger server dependencies.
"""
import argparse
import json
from contextlib import asynccontextmanager
import os
from pathlib import Path
import sys
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--messenger-source", type=Path, required=True)
parser.add_argument("--port", type=int, default=18765)
args = parser.parse_args()
sys.path.insert(0, str(args.messenger_source / "server"))
hardware = Path(__file__).resolve().parents[2] / "Hardware"
temporary = tempfile.TemporaryDirectory(prefix="francis-messenger-")
os.chdir(temporary.name)
os.environ.update(DATABASE_URL="sqlite+aiosqlite:///./test.db", RUNNERS_CONFIG="runners.toml",
                  SECRET_KEY="isolated-test-secret-key", NODE_API_KEY="isolated-test-node-key")
Path("runners.toml").write_text(
    '[runners.volt_experiment]\n'
    'command = ' + json.dumps('"' + Path(sys.executable).as_posix() + '" -m vn_hal.messenger_experiment {args}') + '\n'
    'workdir = ' + json.dumps(hardware.as_posix()) + '\n', encoding="utf-8")

from fastapi import FastAPI
import uvicorn
from app.api import auth, jobs, nodes, node_worker, billing
from app.database import Base, engine, AsyncSessionLocal
from app.models.user import User
from app.models.node import Node
from app.models.job import Job
from app.models.service import ServiceType, UserServiceQuota


@asynccontextmanager
async def lifespan(app):
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    async with AsyncSessionLocal() as db:
        db.add(User(id=1, username="francis_test", email="test@example.org",
                    hashed_password=auth.pwd_ctx.hash("test & password=42"), quota_seconds=None))
        db.add(Node(id=1, name="Test VOLT worker", url=f"http://127.0.0.1:{args.port}",
                    api_key="isolated-test-node-key", status="online", is_active=True))
        await db.commit()
    yield
    await engine.dispose()


app = FastAPI(lifespan=lifespan)
for router in (auth.router, jobs.router, nodes.router, node_worker.router, billing.router):
    app.include_router(router)
uvicorn.run(app, host="127.0.0.1", port=args.port, log_level="warning")
