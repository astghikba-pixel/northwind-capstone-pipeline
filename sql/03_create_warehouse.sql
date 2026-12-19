-- =====================================================================
-- 03_create_warehouse.sql
-- Star schema DDL inside the dw schema + independent Date dimension
-- generator (1990-01-01 .. 9999-12-31).
--
--                    dim_date (x3 roles: order / required / shipped)
--                        |
--   dim_customer --- fact_sales --- dim_product (product+category+supplier)
--                    /        \
--          dim_employee      dim_shipper
--
-- Grain of fact_sales: one row per order line (orderID + productID).
-- Surrogate keys: *_key columns. Natural keys: *_id columns (UNIQUE).
-- Idempotent: CREATE ... IF NOT EXISTS + a date generator that only
-- inserts missing dates.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Dimensions
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.dim_customer (
    customer_key        INT            NOT NULL AUTO_INCREMENT,
    customer_id         VARCHAR(10)    NOT NULL,
    company_name        VARCHAR(100)   NULL,
    contact_name        VARCHAR(60)    NULL,
    contact_title       VARCHAR(60)    NULL,
    address             VARCHAR(120)   NULL,
    city                VARCHAR(50)    NULL,
    region              VARCHAR(50)    NULL,
    postal_code         VARCHAR(20)    NULL,
    country             VARCHAR(50)    NULL,
    continent           VARCHAR(20)    NULL,
    phone               VARCHAR(30)    NULL,
    PRIMARY KEY (customer_key),
    UNIQUE KEY uq_dim_customer_id (customer_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_product (
    product_key          INT            NOT NULL AUTO_INCREMENT,
    product_id           INT            NOT NULL,
    product_name         VARCHAR(100)   NULL,
    quantity_per_unit    VARCHAR(50)    NULL,
    list_unit_price      DECIMAL(19,4)  NULL,
    price_band           VARCHAR(10)    NULL,
    units_in_stock       SMALLINT       NULL,
    units_on_order       SMALLINT       NULL,
    reorder_level        SMALLINT       NULL,
    is_discontinued      TINYINT        NOT NULL DEFAULT 0,
    product_status       VARCHAR(15)    NULL,
    category_id          INT            NULL,
    category_name        VARCHAR(50)    NULL,
    category_description TEXT           NULL,
    supplier_id          INT            NULL,
    supplier_name        VARCHAR(100)   NULL,
    supplier_city        VARCHAR(50)    NULL,
    supplier_country     VARCHAR(50)    NULL,
    PRIMARY KEY (product_key),
    UNIQUE KEY uq_dim_product_id (product_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_employee (
    employee_key        INT            NOT NULL AUTO_INCREMENT,
    employee_id         INT            NOT NULL,
    first_name          VARCHAR(50)    NULL,
    last_name           VARCHAR(50)    NULL,
    full_name           VARCHAR(101)   NULL,
    title               VARCHAR(60)    NULL,
    title_of_courtesy   VARCHAR(25)    NULL,
    birth_date          DATE           NULL,
    hire_date           DATE           NULL,
    city                VARCHAR(50)    NULL,
    country             VARCHAR(50)    NULL,
    manager_id          INT            NULL,
    manager_name        VARCHAR(101)   NULL,
    sales_region        VARCHAR(50)    NULL,
    territory_count     INT            NULL,
    PRIMARY KEY (employee_key),
    UNIQUE KEY uq_dim_employee_id (employee_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_shipper (
    shipper_key         INT            NOT NULL AUTO_INCREMENT,
    shipper_id          INT            NOT NULL,
    company_name        VARCHAR(100)   NULL,
    phone               VARCHAR(30)    NULL,
    PRIMARY KEY (shipper_key),
    UNIQUE KEY uq_dim_shipper_id (shipper_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_date (
    date_key             INT           NOT NULL,   -- YYYYMMDD
    full_date            DATE          NOT NULL,
    year                 SMALLINT      NOT NULL,
    semester             TINYINT       NOT NULL,   -- 1 = Jan-Jun, 2 = Jul-Dec
    quarter              TINYINT       NOT NULL,
    quarter_name         CHAR(2)       NOT NULL,   -- Q1..Q4
    year_quarter         CHAR(7)       NOT NULL,   -- 1997-Q3
    month_num            TINYINT       NOT NULL,
    month_name           VARCHAR(10)   NOT NULL,
    month_short          CHAR(3)       NOT NULL,
    `year_month`         CHAR(7)       NOT NULL,   -- 1997-08
    year_month_num       INT           NOT NULL,   -- 199708 (sort key)
    iso_week_of_year     TINYINT       NOT NULL,
    day_of_month         TINYINT       NOT NULL,
    day_of_year          SMALLINT      NOT NULL,
    day_of_week          TINYINT       NOT NULL,   -- 1 = Monday .. 7 = Sunday
    day_name             VARCHAR(10)   NOT NULL,
    day_short            CHAR(3)       NOT NULL,
    is_weekend           TINYINT       NOT NULL,
    is_weekday           TINYINT       NOT NULL,
    first_day_of_month   DATE          NOT NULL,
    last_day_of_month    DATE          NOT NULL,
    is_month_end         TINYINT       NOT NULL,
    first_day_of_quarter DATE          NOT NULL,
    fiscal_year          SMALLINT      NOT NULL,   -- fiscal year starts 1 July
    fiscal_quarter       TINYINT       NOT NULL,
    fiscal_month         TINYINT       NOT NULL,
    PRIMARY KEY (date_key),
    UNIQUE KEY uq_dim_date_full_date (full_date)
);

-- ---------------------------------------------------------------------
-- Fact table
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.fact_sales (
    sales_key           BIGINT         NOT NULL AUTO_INCREMENT,
    order_id            INT            NOT NULL,   -- degenerate dimension
    product_id          INT            NOT NULL,   -- part of the natural line key
    customer_key        INT            NOT NULL,
    product_key         INT            NOT NULL,
    employee_key        INT            NOT NULL,
    shipper_key         INT            NOT NULL,
    order_date_key      INT            NOT NULL,
    required_date_key   INT            NOT NULL,
    shipped_date_key    INT            NULL,       -- NULL = not shipped yet
    unit_price          DECIMAL(19,4)  NOT NULL,
    quantity            SMALLINT       NOT NULL,
    discount            DECIMAL(5,4)   NOT NULL,
    gross_amount        DECIMAL(19,4)  NOT NULL,   -- unit_price * quantity
    discount_amount     DECIMAL(19,4)  NOT NULL,   -- gross_amount * discount
    net_amount          DECIMAL(19,4)  NOT NULL,   -- gross_amount - discount_amount
    freight_allocated   DECIMAL(19,4)  NOT NULL,   -- order freight split by line gross share
    days_to_ship        SMALLINT       NULL,
    is_shipped          TINYINT        NOT NULL,
    is_late             TINYINT        NULL,       -- shipped after required date
    ship_city           VARCHAR(50)    NULL,
    ship_country        VARCHAR(50)    NULL,
    PRIMARY KEY (sales_key),
    UNIQUE KEY uq_fact_sales_line (order_id, product_id),
    KEY ix_fact_customer (customer_key),
    KEY ix_fact_product (product_key),
    KEY ix_fact_employee (employee_key),
    KEY ix_fact_shipper (shipper_key),
    KEY ix_fact_order_date (order_date_key),
    CONSTRAINT fk_fact_customer  FOREIGN KEY (customer_key)      REFERENCES dw.dim_customer (customer_key),
    CONSTRAINT fk_fact_product   FOREIGN KEY (product_key)       REFERENCES dw.dim_product  (product_key),
    CONSTRAINT fk_fact_employee  FOREIGN KEY (employee_key)      REFERENCES dw.dim_employee (employee_key),
    CONSTRAINT fk_fact_shipper   FOREIGN KEY (shipper_key)       REFERENCES dw.dim_shipper  (shipper_key),
    CONSTRAINT fk_fact_order_dt  FOREIGN KEY (order_date_key)    REFERENCES dw.dim_date     (date_key),
    CONSTRAINT fk_fact_req_dt    FOREIGN KEY (required_date_key) REFERENCES dw.dim_date     (date_key),
    CONSTRAINT fk_fact_ship_dt   FOREIGN KEY (shipped_date_key)  REFERENCES dw.dim_date     (date_key)
);

-- ---------------------------------------------------------------------
-- Independent Date dimension generator
-- A 10-row digits table is cross-joined 7 times (0 .. 9,999,999 day
-- offsets), which covers 1990-01-01 .. 9999-12-31 (~2.93 million days).
-- The procedure is idempotent: if every date already exists it does
-- nothing, otherwise INSERT IGNORE adds only the missing dates.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.util_digits (
    n TINYINT NOT NULL,
    PRIMARY KEY (n)
);

INSERT IGNORE INTO dw.util_digits (n)
VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

DROP PROCEDURE IF EXISTS dw.sp_build_dim_date;

DELIMITER $$
CREATE PROCEDURE dw.sp_build_dim_date (IN p_start DATE, IN p_end DATE)
BEGIN
    DECLARE v_expected INT;
    DECLARE v_existing INT;

    SET v_expected = DATEDIFF(p_end, p_start) + 1;
    SELECT COUNT(*) INTO v_existing
      FROM dw.dim_date
     WHERE full_date BETWEEN p_start AND p_end;

    IF v_existing < v_expected THEN
        SET SESSION lc_time_names = 'en_US';

        INSERT IGNORE INTO dw.dim_date (
            date_key, full_date, year, semester, quarter, quarter_name, year_quarter,
            month_num, month_name, month_short, `year_month`, year_month_num,
            iso_week_of_year, day_of_month, day_of_year, day_of_week, day_name, day_short,
            is_weekend, is_weekday, first_day_of_month, last_day_of_month, is_month_end,
            first_day_of_quarter, fiscal_year, fiscal_quarter, fiscal_month
        )
        SELECT
            YEAR(d) * 10000 + MONTH(d) * 100 + DAY(d),
            d,
            YEAR(d),
            IF(MONTH(d) <= 6, 1, 2),
            QUARTER(d),
            CONCAT('Q', QUARTER(d)),
            CONCAT(YEAR(d), '-Q', QUARTER(d)),
            MONTH(d),
            MONTHNAME(d),
            LEFT(MONTHNAME(d), 3),
            DATE_FORMAT(d, '%Y-%m'),
            YEAR(d) * 100 + MONTH(d),
            WEEK(d, 3),
            DAY(d),
            DAYOFYEAR(d),
            WEEKDAY(d) + 1,
            DAYNAME(d),
            LEFT(DAYNAME(d), 3),
            IF(WEEKDAY(d) >= 5, 1, 0),
            IF(WEEKDAY(d) >= 5, 0, 1),
            DATE_SUB(d, INTERVAL DAY(d) - 1 DAY),
            LAST_DAY(d),
            IF(d = LAST_DAY(d), 1, 0),
            MAKEDATE(YEAR(d), 1) + INTERVAL (QUARTER(d) - 1) QUARTER,
            IF(MONTH(d) >= 7, YEAR(d) + 1, YEAR(d)),
            CEIL((MOD(MONTH(d) + 5, 12) + 1) / 3),
            MOD(MONTH(d) + 5, 12) + 1
        FROM (
            SELECT DATE_ADD(p_start, INTERVAL nums.n DAY) AS d
            FROM (
                SELECT a.n
                     + b.n * 10
                     + c.n * 100
                     + e.n * 1000
                     + f.n * 10000
                     + g.n * 100000
                     + h.n * 1000000 AS n
                FROM dw.util_digits a
                CROSS JOIN dw.util_digits b
                CROSS JOIN dw.util_digits c
                CROSS JOIN dw.util_digits e
                CROSS JOIN dw.util_digits f
                CROSS JOIN dw.util_digits g
                CROSS JOIN dw.util_digits h
            ) AS nums
            WHERE nums.n < v_expected
        ) AS dates;
    END IF;
END$$
DELIMITER ;

CALL dw.sp_build_dim_date('1990-01-01', '9999-12-31');
