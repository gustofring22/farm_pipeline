"""Data-quality checks that run from Python and write to staging.dq_issues.

Each check returns rows shaped like the table:
    (run_id, source_table, source_row, rule, severity, detail)
"""
import logging

import psycopg
from psycopg import sql

log = logging.getLogger(__name__)

Issue = tuple[str, str, int, str, str, str]

INSERT_ISSUE = """
    INSERT INTO staging.dq_issues
        (run_id, source_table, source_row, rule, severity, detail)
    VALUES (%s, %s, %s, %s, %s, %s)
    ON CONFLICT (run_id, source_table, source_row, rule) DO NOTHING
"""


def insert_issues(conn: psycopg.Connection, issues: list[Issue]) -> None:
    if not issues:
        return
    with conn.cursor() as cur:
        cur.executemany(INSERT_ISSUE, issues)


def negative_value_issues(conn: psycopg.Connection, config: dict, run_id: str) -> list[Issue]:
    """Flag negative values in every column marked non_negative in config.yaml."""
    issues = []
    for tab, t in config["tabs"].items():
        for col in t["columns"]:
            if not col.get("non_negative"):
                continue
            query = sql.SQL(
                "SELECT sheet_row_id, {c} FROM {tbl} WHERE {c} < 0 ORDER BY sheet_row_id"
            ).format(
                c=sql.Identifier(col["db_column"]),
                tbl=sql.Identifier("staging", t["table"]),
            )
            for sheet_row_id, value in conn.execute(query):
                issues.append((
                    run_id,
                    t["table"],
                    sheet_row_id,
                    f"negative_{col['db_column']}",
                    "error",
                    f"{tab} row {sheet_row_id}: {col['header']} is {value}, which cannot be negative",
                ))
    return issues


def missing_customer_issues(conn: psycopg.Connection, run_id: str) -> list[Issue]:
    query = """
        SELECT sheet_row_id, trays, entry_date
        FROM staging.sales
        WHERE customer IS NULL
        ORDER BY sheet_row_id
    """
    return [
        (run_id, "sales", row_id, "missing_customer", "error",
         f"Sales row {row_id}: customer is missing, but trays is {trays} on {entry_date}")
        for row_id, trays, entry_date in conn.execute(query)
    ]


def unpaid_issues(conn: psycopg.Connection, run_id: str) -> list[Issue]:
    query = """
        SELECT sheet_row_id, trays, entry_date
        FROM staging.sales
        WHERE lower(paid) IN ('no', 'false', 'n')
        ORDER BY sheet_row_id
    """
    return [
        (run_id, "sales", row_id, "unpaid", "warning",
         f"Sales row {row_id}: unpaid sale of {trays} trays on {entry_date}")
        for row_id, trays, entry_date in conn.execute(query)
    ]


def python_dq_checks(conn: psycopg.Connection, config: dict, run_id: str) -> None:
    checks = {
        "negative_values": lambda: negative_value_issues(conn, config, run_id),
        "missing_customers": lambda: missing_customer_issues(conn, run_id),
        "unpaid_sales": lambda: unpaid_issues(conn, run_id),
    }
    for name, check in checks.items():
        issues = check()
        insert_issues(conn, issues)
        log.info("check  %-18s %5d issues", name, len(issues))