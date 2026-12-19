"""Phase 1: extract the 11 raw Northwind CSV files and load them 1:1 into stg.

* extract_raw_files(): downloads <table>.csv from the source repository into
  data/raw/raw_<table>.csv (skipped when the file is already there, unless
  refresh=True), so the pipeline also works offline from the committed files.
* load_staging(): TRUNCATE + bulk INSERT of every stg table. Column names are
  taken from the CSV header unchanged; the literal text 'NULL' and empty
  strings become SQL NULL. Truncate-and-reload makes the step repeatable:
  staging is always an exact copy of the source files.
"""
from __future__ import annotations

import logging
import urllib.request

import pandas as pd

from src import config
from src.db_connector import get_connection

log = logging.getLogger(__name__)

BATCH_SIZE = 1000


def raw_path(table: str):
    return config.DATA_RAW_DIR / f"raw_{table}.csv"


def extract_raw_files(refresh: bool = False) -> None:
    """Download the 11 source CSV files into data/raw/."""
    config.DATA_RAW_DIR.mkdir(parents=True, exist_ok=True)
    for table in config.SOURCE_TABLES:
        target = raw_path(table)
        if target.exists() and not refresh:
            log.info("  %-22s already in data/raw (skip download)", table)
            continue
        url = f"{config.SOURCE_BASE_URL}/{table}.csv"
        log.info("  downloading %s", url)
        with urllib.request.urlopen(url, timeout=60) as resp:
            target.write_bytes(resp.read())


def read_raw_csv(table: str) -> pd.DataFrame:
    """Read a raw CSV as text (no type inference, no column changes)."""
    df = pd.read_csv(raw_path(table), dtype=str, keep_default_na=False, encoding="utf-8")
    df.columns = [c.strip() for c in df.columns]
    return df


def _clean_value(v):
    if v is None:
        return None
    v = str(v)
    return None if v == "" or v.upper() == "NULL" else v


def load_staging() -> dict[str, int]:
    """Truncate and reload every stg table; returns row counts."""
    counts: dict[str, int] = {}
    with get_connection(config.STG_SCHEMA) as conn:
        with conn.cursor() as cur:
            for table in config.SOURCE_TABLES:
                df = read_raw_csv(table)

                # The CSV header must match the 1:1 staging table exactly.
                cur.execute(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_schema = %s AND table_name = %s ORDER BY ordinal_position",
                    (config.STG_SCHEMA, table),
                )
                db_cols = [r[0] for r in cur.fetchall()]
                if [c.lower() for c in db_cols] != [c.lower() for c in df.columns]:
                    raise ValueError(
                        f"Column mismatch for stg.{table}: csv={list(df.columns)} db={db_cols}"
                    )

                cur.execute(f"TRUNCATE TABLE `{config.STG_SCHEMA}`.`{table}`")
                cols = ", ".join(f"`{c}`" for c in df.columns)
                params = ", ".join(["%s"] * len(df.columns))
                sql = f"INSERT INTO `{config.STG_SCHEMA}`.`{table}` ({cols}) VALUES ({params})"
                rows = [tuple(_clean_value(v) for v in rec) for rec in df.itertuples(index=False)]
                for start in range(0, len(rows), BATCH_SIZE):
                    cur.executemany(sql, rows[start:start + BATCH_SIZE])
                counts[table] = len(rows)
                log.info("  stg.%-22s %6d rows", table, len(rows))
    return counts


def run(refresh: bool = False) -> dict[str, int]:
    extract_raw_files(refresh=refresh)
    return load_staging()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    run()
