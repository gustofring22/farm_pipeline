import json
import logging
import uuid
from datetime import datetime, timezone
from logging.handlers import RotatingFileHandler
from pathlib import Path

from validate_sheet import validate_sheet, SheetValidationError

LOG_DIR = Path("logs")
LOG_FILE = "structure_validation.log"
JSONL_FILE = "structure_validation.jsonl"


def new_run_id():
    """Sortable, unique id, e.g. 20261102T143015Z-a1b2c3."""
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    return f"{stamp}-{uuid.uuid4().hex[:6]}"


def get_logger(log_dir=LOG_DIR):
    log_dir = Path(log_dir)
    log_dir.mkdir(parents=True, exist_ok=True)

    logger = logging.getLogger("structure_validation")
    if logger.handlers:               # already configured, avoid duplicate lines
        return logger

    logger.setLevel(logging.INFO)
    logger.propagate = False

    fmt = logging.Formatter("%(asctime)s | %(levelname)-8s | %(message)s",
                            "%Y-%m-%d %H:%M:%S")

    file_handler = RotatingFileHandler(log_dir / LOG_FILE, maxBytes=1_000_000,
                                       backupCount=5, encoding="utf-8")
    file_handler.setFormatter(fmt)

    console = logging.StreamHandler()
    console.setFormatter(fmt)

    logger.addHandler(file_handler)
    logger.addHandler(console)
    return logger


def log_validation_result(result, run_id, sheet_title="", log_dir=LOG_DIR):
    logger = get_logger(log_dir)

    logger.info("run_id=%s | START structure validation | sheet=%s", run_id, sheet_title)

    for p in result.problems:
        level = logging.ERROR if p["level"] == "failure" else logging.WARNING
        logger.log(level, "run_id=%s | tab=%s | code=%s | %s",
                   run_id, p["tab"], p["code"], p["message"])

    status = "PASSED" if result.ok else "FAILED"
    logger.info("run_id=%s | END %s | tabs_checked=%d | failures=%d | warnings=%d",
                run_id, status, len(result.tabs_checked),
                len(result.failures), len(result.warnings))

    record = {
        "run_id": run_id,
        "logged_at": datetime.now(timezone.utc).isoformat(),
        "sheet": sheet_title,
        "status": status,
        "tabs_checked": result.tabs_checked,
        "failure_count": len(result.failures),
        "warning_count": len(result.warnings),
        "problems": result.problems,
    }
    with open(Path(log_dir) / JSONL_FILE, "a", encoding="utf-8") as f:
        f.write(json.dumps(record) + "\n")


def run_validation(sh, config, run_id=None, log_dir=LOG_DIR):
    """Validate, log the outcome, then raise if there were failures."""
    run_id = run_id or new_run_id()

    try:
        result = validate_sheet(sh, config, raise_on_failure=False)
    except Exception:
        get_logger(log_dir).exception("run_id=%s | validation crashed", run_id)
        raise

    log_validation_result(result, run_id, sheet_title=sh.title, log_dir=log_dir)

    if not result.ok:
        raise SheetValidationError(result)
    return result, run_id