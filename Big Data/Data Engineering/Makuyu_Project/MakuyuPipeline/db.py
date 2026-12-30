"""Database helpers shared by the whole pipeline."""
import logging
import os
from pathlib import Path

import psycopg
from dotenv import load_dotenv

load_dotenv()

log = logging.getLogger(__name__)


def connect() -> psycopg.Connection:
    """Open a connection to the database named in DATABASE_URL."""
    return psycopg.connect(os.environ["DATABASE_URL"], prepare_threshold=None)


def run_sql_dir(conn: psycopg.Connection, folder: str, params: dict | None = None) -> None:
    """Run every .sql file in a folder, in filename order.

    Pass params only when the files use %(name)s placeholders. With params,
    each file must hold a single statement and any literal % must be written %%.
    """
    for f in sorted(Path(folder).glob("*.sql")):
        conn.execute(f.read_text(), params)
        log.info("ran %s", f.name)