"""Pipeline entry point: Google Sheet -> raw -> staging -> data-quality checks."""
import logging
import os
import time
from urllib.parse import urlparse

from db import connect, run_sql_dir
from dq import python_dq_checks
from load import load
from marts import run_marts
from pipeline_logging import set_run_id, setup_logging
from sheets import extract, open_sheet
from validate_sheet import SheetValidationError, load_config, validate_sheet
from validation_log import new_run_id, run_validation

CONFIG_FILE = "config.yaml"
MIGRATIONS_DIR = "sql/migrations"
TRANSFORMATIONS_DIR = "sql/transformations"
DQ_CHECKS_DIR = "sql/dq_checks"
MARTS_DIR = "sql/marts"

log = logging.getLogger("pipeline")


def validate(sh, config: dict) -> None:
    try:
        result = validate_sheet(sh, config)
        log.info("Sheet validation passed\n%s", result.report())
    except SheetValidationError as e:
        log.error("Sheet validation failed\n%s", e.result.report())
        raise


def run_pipeline(run_id: str) -> None:
    sh = open_sheet()
    config = load_config(CONFIG_FILE)
    validate(sh, config)
    run_validation(sh, config, run_id=run_id)

    frames = extract(sh, config)

    # One connection and one transaction: if any step fails, nothing is committed.
    with connect() as conn:
        run_sql_dir(conn, MIGRATIONS_DIR)
        load(conn, frames, config, run_id)
        run_sql_dir(conn, TRANSFORMATIONS_DIR)
        run_sql_dir(conn, DQ_CHECKS_DIR, {"run_id": run_id})
        python_dq_checks(conn, config, run_id)
        run_marts(conn, MARTS_DIR)


def ingest_data() -> None:
    run_id = new_run_id()
    set_run_id(run_id)
    host = urlparse(os.environ["DATABASE_URL"]).hostname
    started = time.monotonic()

    log.info("START ingest | host=%s", host, extra={"data": {"host": host}})
    try:
        run_pipeline(run_id)
    except Exception:
        duration = round(time.monotonic() - started, 1)
        log.exception(
            "END ingest | status=FAILED | duration_s=%s", duration,
            extra={"data": {"status": "FAILED", "duration_s": duration}},
        )
        raise
    duration = round(time.monotonic() - started, 1)
    log.info(
        "END ingest | status=SUCCEEDED | duration_s=%s", duration,
        extra={"data": {"status": "SUCCEEDED", "duration_s": duration}},
    )


def main() -> None:
    setup_logging()
    ingest_data()


if __name__ == "__main__":
    main()