-- =====================================================================
-- 01_create_db_and_schemas.sql
-- Northwind Capstone: analytical database with two isolated schemas.
--
-- In MySQL a SCHEMA is the same object as a DATABASE, so the analytical
-- "database" is physically made of two isolated schemas:
--   stg : 1:1 raw staging tables loaded from CSV (no transformations)
--   dw  : star schema (facts + dimensions) loaded with idempotent upserts
-- Idempotent: safe to run any number of times.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS stg
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_unicode_ci;

CREATE SCHEMA IF NOT EXISTS dw
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_unicode_ci;
