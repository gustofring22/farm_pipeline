"""Validate a Google Sheet's structure (tabs + headers) against config.yaml."""
from dataclasses import dataclass, field

import yaml


class SheetValidationError(Exception):
    """Raised when the sheet fails validation and the caller asked to stop."""

    def __init__(self, result):
        self.result = result
        super().__init__(f"Sheet validation failed with {len(result.failures)} failure(s).")


@dataclass
class ValidationResult:
    problems: list = field(default_factory=list)
    tabs_checked: list = field(default_factory=list)

    @property
    def failures(self):
        return [p for p in self.problems if p["level"] == "failure"]

    @property
    def warnings(self):
        return [p for p in self.problems if p["level"] == "warning"]

    @property
    def ok(self):
        return not self.failures

    def report(self):
        lines = [f'{p["level"].upper()} - {p["message"]}' for p in self.problems]
        if not self.problems:
            lines.append("All checks passed.")
        else:
            lines.append(f"{len(self.failures)} failure(s), {len(self.warnings)} warning(s).")
        return "\n".join(lines)


def load_config(path="config.yaml"):
    with open(path, "r") as f:
        return yaml.safe_load(f)


def col_letter(i):
    s = ""
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        s = chr(65 + r) + s
    return s


def compare_headers(tab, kind, expected, actual, trim=True):
    def problem(level, code, message):
        return {"level": level, "tab": tab, "code": code, "message": message}

    exp = [h.strip() if trim else h for h in expected]
    act = [("" if h is None else str(h)) for h in actual]
    if trim:
        act = [h.strip() for h in act]
    while act and act[-1] == "":
        act.pop()

    if not act:
        return [problem("failure", "empty_header", f"{tab}: the header row is empty. Is the header in the configured header row?")]

    out = []
    for i, h in enumerate(act):
        if h == "":
            out.append(problem("failure", "blank", f"{tab}: column {col_letter(i)} has a blank header."))
    seen = set()
    for i, h in enumerate(act):
        if h and h in seen:
            out.append(problem("failure", "duplicate", f"{tab}: header '{h}' appears more than once (column {col_letter(i)})."))
        seen.add(h)
    if out:
        return out

    if act == exp:
        return []

    missing = [h for h in exp if h not in act]
    new = [h for h in act if h not in exp]

    if len(exp) == len(act):
        for i, (e, a) in enumerate(zip(exp, act)):
            if e in missing and a in new:
                out.append(problem("failure", "renamed",
                    f"{tab}: column {col_letter(i)} looks renamed from '{e}' to '{a}'. "
                    f"Rename it back, or update config.yaml if this change is approved."))
                missing.remove(e)
                new.remove(a)

    for h in missing:
        out.append(problem("failure", "missing",
            f"{tab}: column '{h}' (expected in column {col_letter(exp.index(h))}) is missing from the sheet."))
    for h in new:
        out.append(problem("warning" if kind == "reference" else "failure", "new",
            f"{tab}: unexpected column '{h}' in column {col_letter(act.index(h))}, not in config.yaml."))

    if not missing and not new and not out:
        out.append(problem("failure", "reordered",
            f"{tab}: the columns are in a different order. Expected: {exp}. Found: {act}."))
    return out


def validate_sheet(sh, config, raise_on_failure=True):
    """
    Check the tabs and header rows of an open gspread Spreadsheet `sh`
    against `config` (the parsed config.yaml).

    Returns a ValidationResult. If raise_on_failure is True, raises
    SheetValidationError when any failure is found.
    """
    config_tabs = config["tabs"]
    ignore = set(config.get("tabs_to_ignore", []))
    unknown_level = "failure" if config.get("unknown_tabs") == "fail" else "warning"
    header_row = config["header_row"]

    result = ValidationResult()

    sheet_tabs = {
        ws.title.strip(): ws
        for ws in sh.worksheets()
        if ws.title.strip() not in ignore
    }
    expected_tabs, actual_tabs = set(config_tabs), set(sheet_tabs)

    for name in sorted(expected_tabs - actual_tabs):
        result.problems.append({"level": "failure", "tab": name, "code": "missing_tab",
                                "message": f"Tab '{name}' is in config.yaml but not in the sheet."})
    for name in sorted(actual_tabs - expected_tabs):
        result.problems.append({"level": unknown_level, "tab": name, "code": "unknown_tab",
                                "message": f"Tab '{name}' is in the sheet but not in config.yaml."})

    result.tabs_checked = sorted(expected_tabs & actual_tabs)

    for name in result.tabs_checked:
        tab_cfg = config_tabs[name]
        expected = [col["header"] for col in tab_cfg["columns"]]
        actual = sheet_tabs[name].row_values(header_row)
        kind = tab_cfg.get("kind", "data")
        result.problems.extend(compare_headers(name, kind, expected, actual))

    if raise_on_failure and not result.ok:
        raise SheetValidationError(result)
    return result