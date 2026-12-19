"""Phase 2: build the dw star schema from stg with idempotent SQL.

create_structures(): runs 01-03 (schemas, staging DDL, warehouse DDL and the
                     date-dimension generator).
load_warehouse():   runs 04 (dimension upserts) and 05 (fact upsert) inside
                     one transaction, then validates the result.
"""
from __future__ import annotations

import logging

from src import config
from src.db_connector import execute_sql_file, get_connection

log = logging.getLogger(__name__)


def create_structures() -> None:
    with get_connection() as conn:
        for script in config.SQL_CREATE_SCRIPTS:
            execute_sql_file(config.SQL_DIR / script, conn)


def load_warehouse() -> None:
    with get_connection() as conn:
        for script in config.SQL_TRANSFORM_SCRIPTS:
            execute_sql_file(config.SQL_DIR / script, conn)


VALIDATION_QUERIES = {
    "stg order lines vs fact rows (must be equal)":
        "SELECT (SELECT COUNT(*) FROM stg.order_details) - (SELECT COUNT(*) FROM dw.fact_sales)",
    "duplicate fact lines (must be 0)":
        "SELECT COUNT(*) FROM (SELECT order_id, product_id FROM dw.fact_sales "
        "GROUP BY order_id, product_id HAVING COUNT(*) > 1) d",
    "fact rows without customer (must be 0)":
        "SELECT COUNT(*) FROM dw.fact_sales f LEFT JOIN dw.dim_customer d "
        "ON d.customer_key = f.customer_key WHERE d.customer_key IS NULL",
    "fact rows without product (must be 0)":
        "SELECT COUNT(*) FROM dw.fact_sales f LEFT JOIN dw.dim_product d "
        "ON d.product_key = f.product_key WHERE d.product_key IS NULL",
    "fact rows without order date (must be 0)":
        "SELECT COUNT(*) FROM dw.fact_sales f LEFT JOIN dw.dim_date d "
        "ON d.date_key = f.order_date_key WHERE d.date_key IS NULL",
    "net sales stg vs dw difference (must be 0)":
        "SELECT ROUND((SELECT SUM(ROUND(unitPrice*quantity,4) - ROUND(unitPrice*quantity*discount,4)) "
        "FROM stg.order_details) - (SELECT SUM(net_amount) FROM dw.fact_sales), 2)",
}


def validate() -> dict[str, float]:
    results = {}
    with get_connection() as conn, conn.cursor() as cur:
        for name, sql in VALIDATION_QUERIES.items():
            cur.execute(sql)
            value = cur.fetchone()[0]
            results[name] = float(value or 0)
            status = "OK " if not value else "FAIL"
            log.info("  [%s] %-45s %s", status, name, value)
    failed = [k for k, v in results.items() if v != 0]
    if failed:
        raise RuntimeError(f"Warehouse validation failed: {failed}")
    return results


def run() -> None:
    load_warehouse()
    validate()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    run()
