"""Append new sheet rows to the raw schema."""
import logging

import pandas as pd
import psycopg
from psycopg import sql

log = logging.getLogger(__name__)

RAW_SCHEMA = "raw"


def load_tab(cur: psycopg.Cursor, name: str, table: str, df: pd.DataFrame, run_id: str) -> None:
    """Insert only rows newer than the highest sheet_row_id already in raw."""
    cur.execute(
        sql.SQL("SELECT COALESCE(MAX(sheet_row_id), 1) FROM {}.{}").format(
            sql.Identifier(RAW_SCHEMA), sql.Identifier(table)
        )
    )
    last = cur.fetchone()[0]

    new = df[df["sheet_row_id"] > last] if not df.empty else df
    if new.empty:
        log.info("insert %-18s %5d new rows", name, 0)
        return

    cols = ["run_id", *new.columns]
    data = [
        (run_id, *[None if pd.isna(v) else v for v in row])
        for row in new.itertuples(index=False, name=None)
    ]
    query = sql.SQL("INSERT INTO {}.{} ({}) VALUES ({})").format(
        sql.Identifier(RAW_SCHEMA),
        sql.Identifier(table),
        sql.SQL(", ").join(map(sql.Identifier, cols)),
        sql.SQL(", ").join(sql.Placeholder() * len(cols)),
    )
    cur.executemany(query, data)
    log.info("insert %-18s %5d new rows", name, len(data))


def load(conn: psycopg.Connection, frames: dict[str, pd.DataFrame], config: dict, run_id: str) -> None:
    with conn.cursor() as cur:
        for name, df in frames.items():
            load_tab(cur, name, config["tabs"][name]["table"], df, run_id)