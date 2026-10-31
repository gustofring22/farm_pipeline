import os, gspread
from dotenv import load_dotenv

load_dotenv()
gc = gspread.service_account(filename=os.environ["GOOGLE_APPLICATION_CREDENTIALS"],
                             scopes=['https://www.googleapis.com/auth/spreadsheets'])

sh = gc.open_by_key(os.environ["SHEET_ID"])
for ws in sh.worksheets():
    rows = ws.get_all_values()
    print(ws.title, "-", len(rows), "rows read")
    for r in rows[:5]:
        print("   ", r[:6])
