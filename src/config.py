"""Central configuration: database connection and project paths.

Values come from environment variables (or a local .env file that is NOT
committed to Git). Copy .env.example to .env and fill in your password.
"""
from __future__ import annotations

import os
from pathlib import Path

try:  # python-dotenv is optional
    from dotenv import load_dotenv
except ImportError:  # pragma: no cover
    load_dotenv = None

PROJECT_ROOT = Path(__file__).resolve().parents[1]

if load_dotenv is not None:
    load_dotenv(PROJECT_ROOT / ".env")

# --- Database (MySQL 8.x; MariaDB 10.6+ also works) ----------------------
DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "3306"))
DB_USER = os.getenv("DB_USER", "root")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")
STG_SCHEMA = os.getenv("STG_SCHEMA", "stg")
DW_SCHEMA = os.getenv("DW_SCHEMA", "dw")

# --- Paths ---------------------------------------------------------------
DATA_RAW_DIR = PROJECT_ROOT / "data" / "raw"
SQL_DIR = PROJECT_ROOT / "sql"

# --- Source data -----------------------------------------------------------
# Raw Northwind CSV dump (11 normalized OLTP tables).
SOURCE_BASE_URL = os.getenv(
    "SOURCE_BASE_URL",
    "https://raw.githubusercontent.com/tmcnab/northwind-mongo/master",
)

# The 11 source tables: staging table name == source CSV name.
SOURCE_TABLES = [
    "categories",
    "customers",
    "employees",
    "employee_territories",
    "orders",
    "order_details",
    "products",
    "regions",
    "shippers",
    "suppliers",
    "territories",
]

# Order matters: DDL first, then staging load, then dw upserts.
SQL_CREATE_SCRIPTS = [
    "01_create_db_and_schemas.sql",
    "02_create_staging.sql",
    "03_create_warehouse.sql",
]
SQL_TRANSFORM_SCRIPTS = [
    "04_upsert_dimensions.sql",
    "05_upsert_fact_sales.sql",
]
