"""Master pipeline entry point.

    python run_pipeline.py                 # full run (idempotent)
    python run_pipeline.py --refresh-raw   # re-download the raw CSV files
    python run_pipeline.py --runs 2        # run twice and prove idempotency

Steps
  1. Create schemas stg + dw, staging tables, warehouse tables, dim_date.
  2. Extract raw CSV files -> data/raw and load them 1:1 into stg.
  3. Upsert dimensions and fact table stg -> dw, then validate.
  4. Print table row counts and checksums of the dw schema.
"""
from __future__ import annotations

import argparse
import logging
import sys
import time

from src import config, stage_raw_data, transform_warehouse
from src.db_connector import get_connection, table_checksums

log = logging.getLogger("pipeline")


def dw_state() -> dict[str, int]:
    with get_connection() as conn:
        return table_checksums(config.DW_SCHEMA, conn)


def row_counts() -> dict[str, int]:
    with get_connection() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT table_name FROM information_schema.tables "
            "WHERE table_schema = %s AND table_type = 'BASE TABLE' ORDER BY table_name",
            (config.DW_SCHEMA,),
        )
        tables = [r[0] for r in cur.fetchall()]
        counts = {}
        for t in tables:
            cur.execute(f"SELECT COUNT(*) FROM `{config.DW_SCHEMA}`.`{t}`")
            counts[t] = cur.fetchone()[0]
    return counts


def run_once(refresh_raw: bool = False) -> dict[str, int]:
    t0 = time.time()
    log.info("STEP 1/3  create schemas, tables and date dimension")
    transform_warehouse.create_structures()

    log.info("STEP 2/3  extract raw CSV files and load stg (1:1)")
    stage_raw_data.run(refresh=refresh_raw)

    log.info("STEP 3/3  upsert dw dimensions + fact, validate")
    transform_warehouse.run()

    for table, n in row_counts().items():
        log.info("  dw.%-20s %10d rows", table, n)
    state = dw_state()
    log.info("Finished in %.1f s", time.time() - t0)
    return state


def main() -> int:
    parser = argparse.ArgumentParser(description="Northwind stg -> dw pipeline")
    parser.add_argument("--refresh-raw", action="store_true", help="re-download raw CSV files")
    parser.add_argument("--runs", type=int, default=1, help="run N times and compare dw checksums")
    args = parser.parse_args()

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s", datefmt="%H:%M:%S")

    states = []
    for i in range(args.runs):
        log.info("========== PIPELINE RUN %d ==========", i + 1)
        states.append(run_once(refresh_raw=args.refresh_raw and i == 0))

    if args.runs > 1:
        identical = all(s == states[0] for s in states[1:])
        log.info("Idempotency check: dw state identical across %d runs -> %s", args.runs, identical)
        return 0 if identical else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
