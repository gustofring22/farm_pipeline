"""Read the Google Sheet and turn each tab into a DataFrame."""
import logging
import os

import gspread
import pandas as pd

log = logging.getLogger(__name__)

READ_ONLY_SCOPE = "https://www.googleapis.com/auth/spreadsheets.readonly"


def open_sheet() -> gspread.Spreadsheet:
    gc = gspread.service_account(
        filename=os.environ["GOOGLE_APPLICATION_CREDENTIALS"],
        scopes=[READ_ONLY_SCOPE],
    )
    return gc.open_by_key(os.environ["SHEET_ID"])


def cell(row: list[str], position: dict[str, int], header_name: str) -> str | None:
    """Return the cell text, or None when it is missing or blank."""
    i = position[header_name]
    text = row[i] if i < len(row) else ""
    return text if text.strip() != "" else None


def prepare_rows(ws, tab_cfg: dict, header_row: int) -> list[dict]:
    values = ws.get_all_values()
    header = [h.strip() for h in values[header_row - 1]]
    position = {h: i for i, h in enumerate(header)}

    columns = tab_cfg["columns"]
    missing = [c["header"] for c in columns if c["header"] not in position]
    if missing:
        raise KeyError(f"Headers not found in the sheet: {missing}")

    input_cols = [c for c in columns if not c.get("auto")]

    rows = []
    for offset, row in enumerate(values[header_row:]):
        sheet_row_id = header_row + 1 + offset
        if all(cell(row, position, c["header"]) is None for c in input_cols):
            continue
        record = {"sheet_row_id": sheet_row_id}
        for c in columns:
            record[c["db_column"]] = cell(row, position, c["header"])
        rows.append(record)
    return rows


def extract(sh, config: dict) -> dict[str, pd.DataFrame]:
    sheet_tabs = {ws.title: ws for ws in sh.worksheets()}
    frames = {}
    for name, cfg in config["tabs"].items():
        rows = prepare_rows(sheet_tabs[name], cfg, config["header_row"])
        frames[name] = pd.DataFrame(rows)
        log.info("read   %-18s %5d rows", name, len(rows))
    return frames