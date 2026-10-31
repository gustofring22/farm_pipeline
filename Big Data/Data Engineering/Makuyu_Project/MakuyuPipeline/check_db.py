import os
from dotenv import load_dotenv
import psycopg

load_dotenv()
url = os.environ["DATABASE_URL"]
print("pooler in host:", "-pooler" in url.split("@")[1].split("/")[0])
with psycopg.connect(url, connect_timeout=15, prepare_threshold=None) as conn:
    print(conn.execute("SELECT 1").fetchone())
    print(conn.execute("SELECT version()").fetchone()[0])