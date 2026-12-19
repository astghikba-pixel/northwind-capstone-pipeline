-- =====================================================================
-- 05_upsert_fact_sales.sql
-- Idempotent load of dw.fact_sales from stg.orders + stg.order_details.
--
-- Grain: one row per order line (order_id, product_id) -> UNIQUE key.
-- Step 1: UPSERT every staging line (new line -> INSERT, existing -> UPDATE).
-- Step 2: remove fact lines that no longer exist in staging, so dw is an
--         exact mirror of the source and contains no orphan records.
-- Dimension surrogate keys are looked up with INNER JOINs on natural keys
-- (04_upsert_dimensions.sql runs first), and the FOREIGN KEY constraints
-- in dw.fact_sales reject any orphan row.
-- =====================================================================

-- Step 1: UPSERT ------------------------------------------------------
INSERT INTO dw.fact_sales (
    order_id, product_id,
    customer_key, product_key, employee_key, shipper_key,
    order_date_key, required_date_key, shipped_date_key,
    unit_price, quantity, discount,
    gross_amount, discount_amount, net_amount, freight_allocated,
    days_to_ship, is_shipped, is_late, ship_city, ship_country
)
SELECT * FROM (
    SELECT
        od.orderID                                              AS order_id,
        od.productID                                            AS product_id,
        dc.customer_key                                         AS customer_key,
        dp.product_key                                          AS product_key,
        de.employee_key                                         AS employee_key,
        ds.shipper_key                                          AS shipper_key,
        CAST(DATE_FORMAT(o.orderDate,    '%Y%m%d') AS UNSIGNED) AS order_date_key,
        CAST(DATE_FORMAT(o.requiredDate, '%Y%m%d') AS UNSIGNED) AS required_date_key,
        CAST(DATE_FORMAT(o.shippedDate,  '%Y%m%d') AS UNSIGNED) AS shipped_date_key,
        od.unitPrice                                            AS unit_price,
        od.quantity                                             AS quantity,
        od.discount                                             AS discount,
        ROUND(od.unitPrice * od.quantity, 4)                    AS gross_amount,
        ROUND(od.unitPrice * od.quantity * od.discount, 4)      AS discount_amount,
        ROUND(od.unitPrice * od.quantity, 4)
          - ROUND(od.unitPrice * od.quantity * od.discount, 4)  AS net_amount,
        ROUND(
            COALESCE(o.freight, 0) * (od.unitPrice * od.quantity)
            / NULLIF(SUM(od.unitPrice * od.quantity) OVER (PARTITION BY od.orderID), 0)
        , 4)                                                    AS freight_allocated,
        DATEDIFF(o.shippedDate, o.orderDate)                    AS days_to_ship,
        IF(o.shippedDate IS NULL, 0, 1)                         AS is_shipped,
        CASE
            WHEN o.shippedDate IS NULL           THEN NULL
            WHEN o.shippedDate > o.requiredDate  THEN 1
            ELSE 0
        END                                                     AS is_late,
        o.shipCity                                              AS ship_city,
        o.shipCountry                                           AS ship_country
    FROM stg.order_details od
    JOIN stg.orders        o  ON o.orderID      = od.orderID
    JOIN dw.dim_customer   dc ON dc.customer_id = o.customerID
    JOIN dw.dim_product    dp ON dp.product_id  = od.productID
    JOIN dw.dim_employee   de ON de.employee_id = o.employeeID
    JOIN dw.dim_shipper    ds ON ds.shipper_id  = o.shipVia
) AS src
ON DUPLICATE KEY UPDATE
    customer_key      = src.customer_key,
    product_key       = src.product_key,
    employee_key      = src.employee_key,
    shipper_key       = src.shipper_key,
    order_date_key    = src.order_date_key,
    required_date_key = src.required_date_key,
    shipped_date_key  = src.shipped_date_key,
    unit_price        = src.unit_price,
    quantity          = src.quantity,
    discount          = src.discount,
    gross_amount      = src.gross_amount,
    discount_amount   = src.discount_amount,
    net_amount        = src.net_amount,
    freight_allocated = src.freight_allocated,
    days_to_ship      = src.days_to_ship,
    is_shipped        = src.is_shipped,
    is_late           = src.is_late,
    ship_city         = src.ship_city,
    ship_country      = src.ship_country;

-- Step 2: remove lines that disappeared from the source ----------------
DELETE FROM dw.fact_sales
WHERE NOT EXISTS (
    SELECT 1
    FROM stg.order_details od
    WHERE od.orderID   = dw.fact_sales.order_id
      AND od.productID = dw.fact_sales.product_id
);
