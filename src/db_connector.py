"""Database engine wrapper: connections, SQL-file execution, helpers."""
from __future__ import annotations

import logging
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

import pymysql
from sqlalchemy import create_engine
from sqlalchemy.engine import Engine, URL

from src import config

log = logging.getLogger(__name__)


def get_engine(database: str | None = None) -> Engine:
    """SQLAlchemy engine (used by pandas / the notebook)."""
    url = URL.create(
        "mysql+pymysql",
        username=config.DB_USER,
        password=config.DB_PASSWORD,
        host=config.DB_HOST,
        port=config.DB_PORT,
        database=database,
        query={"charset": "utf8mb4"},
    )
    return create_engine(url, pool_pre_ping=True)


@contextmanager
def get_connection(database: str | None = None) -> Iterator[pymysql.connections.Connection]:
    """Raw PyMySQL connection with explicit transaction control."""
    conn = pymysql.connect(
        host=config.DB_HOST,
        port=config.DB_PORT,
        user=config.DB_USER,
        password=config.DB_PASSWORD,
        database=database,
        charset="utf8mb4",
        autocommit=False,
        local_infile=False,
    )
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def split_sql_script(text: str) -> list[str]:
    """Split a MySQL script into statements.

    Understands quoted strings, -- and /* */ comments and the client-side
    ``DELIMITER`` directive (needed for stored procedures), so the same
    .sql files run in MySQL Workbench and from Python.
    """
    statements: list[str] = []
    delimiter = ";"
    buf: list[str] = []
    i, n = 0, len(text)
    at_line_start = True

    while i < n:
        # DELIMITER directive (only at the beginning of a line)
        if at_line_start:
            j = i
            while j < n and text[j] in " \t":
                j += 1
            if text[j:j + 10].upper() == "DELIMITER ":
                end = text.find("\n", j)
                end = n if end == -1 else end
                delimiter = text[j + 10:end].strip()
                i = end + 1
                continue
        ch = text[i]
        at_line_start = False

        if text.startswith("--", i):  # line comment
            end = text.find("\n", i)
            i = n if end == -1 else end
            continue
        if text.startswith("/*", i):  # block comment
            end = text.find("*/", i + 2)
            i = n if end == -1 else end + 2
            continue
        if ch in ("'", '"', "`"):  # quoted string / identifier
            j = i + 1
            while j < n:
                if text[j] == "\\" and ch != "`":
                    j += 2
                    continue
                if text[j] == ch:
                    if j + 1 < n and text[j + 1] == ch:  # doubled quote
                        j += 2
                        continue
                    break
                j += 1
            buf.append(text[i:j + 1])
            i = j + 1
            continue
        if text.startswith(delimiter, i):
            stmt = "".join(buf).strip()
            if stmt:
                statements.append(stmt)
            buf = []
            i += len(delimiter)
            continue
        if ch == "\n":
            at_line_start = True
        buf.append(ch)
        i += 1

    tail = "".join(buf).strip()
    if tail:
        statements.append(tail)
    return statements


def execute_sql_file(path: Path, conn: pymysql.connections.Connection) -> int:
    """Execute every statement of a .sql file on an open connection."""
    statements = split_sql_script(Path(path).read_text(encoding="utf-8"))
    with conn.cursor() as cur:
        for stmt in statements:
            cur.execute(stmt)
            while cur.nextset():  # drain results of CALL statements
                pass
    log.info("  executed %-32s (%d statements)", Path(path).name, len(statements))
    return len(statements)


def table_checksums(schema: str, conn: pymysql.connections.Connection) -> dict[str, int]:
    """CHECKSUM TABLE for every base table in a schema (idempotency proof)."""
    with conn.cursor() as cur:
        cur.execute(
            "SELECT table_name FROM information_schema.tables "
            "WHERE table_schema = %s AND table_type = 'BASE TABLE' ORDER BY table_name",
            (schema,),
        )
        tables = [r[0] for r in cur.fetchall()]
        result = {}
        for t in tables:
            cur.execute(f"CHECKSUM TABLE `{schema}`.`{t}`")
            result[t] = cur.fetchone()[1]
    return result
