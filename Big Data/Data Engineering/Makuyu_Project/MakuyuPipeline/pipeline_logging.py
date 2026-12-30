"""Logging for the ingest pipeline.

Writes every log record to three places:
    logs/ingest_log.txt    human-readable text, rotated at 1 MB
    logs/ingest_log.jsonl  one JSON object per line (JSON Lines), rotated at 1 MB
    console                same text format as the .txt file

Every record carries the run_id, so one run can be pulled out of either file.
Call setup_logging() once at startup; modules just use logging.getLogger(__name__).
"""
import contextvars
import json
import logging
from datetime import datetime, timezone
from logging.handlers import RotatingFileHandler
from pathlib import Path

LOG_DIR = Path("logs")
TEXT_FILE = "ingest_log.txt"
JSON_FILE = "ingest_log.jsonl"

_run_id: contextvars.ContextVar[str] = contextvars.ContextVar("run_id", default="-")


def set_run_id(run_id: str) -> None:
    """Stamp every later log record with this run id."""
    _run_id.set(run_id)


class RunIdFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        record.run_id = _run_id.get()
        return True


class JsonFormatter(logging.Formatter):
    """Format a record as a single-line JSON object."""

    def format(self, record: logging.LogRecord) -> str:
        entry = {
            "timestamp": datetime.fromtimestamp(record.created, timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "run_id": getattr(record, "run_id", "-"),
            "message": record.getMessage(),
        }
        data = getattr(record, "data", None)
        if data:
            entry["data"] = data
        if record.exc_info:
            entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(entry, default=str, ensure_ascii=False)


def setup_logging(log_dir: Path | str = LOG_DIR, level: int = logging.INFO) -> None:
    """Attach the text, JSON and console handlers to the root logger (safe to call twice)."""
    root = logging.getLogger()
    if getattr(root, "_pipeline_configured", False):
        return

    log_dir = Path(log_dir)
    log_dir.mkdir(parents=True, exist_ok=True)

    text_fmt = logging.Formatter(
        "%(asctime)s | %(levelname)-8s | run_id=%(run_id)s | %(name)s | %(message)s",
        "%Y-%m-%d %H:%M:%S",
    )

    text_handler = RotatingFileHandler(
        log_dir / TEXT_FILE, maxBytes=1_000_000, backupCount=5, encoding="utf-8"
    )
    text_handler.setFormatter(text_fmt)

    json_handler = RotatingFileHandler(
        log_dir / JSON_FILE, maxBytes=1_000_000, backupCount=5, encoding="utf-8"
    )
    json_handler.setFormatter(JsonFormatter())

    console = logging.StreamHandler()
    console.setFormatter(text_fmt)

    run_filter = RunIdFilter()
    for handler in (text_handler, json_handler, console):
        handler.addFilter(run_filter)
        root.addHandler(handler)

    root.setLevel(level)
    root._pipeline_configured = True