-- =====================================================================
-- 04_upsert_dimensions.sql
-- Idempotent UPSERT (MySQL: INSERT ... SELECT ... ON DUPLICATE KEY UPDATE)
-- from stg tables into the flattened dw dimension tables.
--
-- How idempotency is guaranteed:
--   * every dimension has a UNIQUE natural key (customer_id, product_id ...)
--   * a new natural key  -> INSERT (a new surrogate key is assigned)
--   * an existing key    -> UPDATE of descriptive attributes only;
--                           the surrogate key never changes
--   => running this script N times on the same staging data always ends
--      in the same rows with the same keys, with no duplicates and no errors.
-- =====================================================================

-- ---------------------------------------------------------------------
-- dim_customer
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_customer (
    customer_id, company_name, contact_name, contact_title, address,
    city, region, postal_code, country, continent, phone
)
SELECT * FROM (
    SELECT
        c.customerID                                  AS customer_id,
        c.companyName                                 AS company_name,
        c.contactName                                 AS contact_name,
        c.contactTitle                                AS contact_title,
        c.address                                     AS address,
        c.city                                        AS city,
        COALESCE(c.region, 'N/A')                     AS region,
        c.postalCode                                  AS postal_code,
        c.country                                     AS country,
        CASE
            WHEN c.country IN ('USA', 'Canada', 'Mexico')            THEN 'North America'
            WHEN c.country IN ('Brazil', 'Argentina', 'Venezuela')   THEN 'South America'
            ELSE 'Europe'
        END                                           AS continent,
        c.phone                                       AS phone
    FROM stg.customers c
) AS src
ON DUPLICATE KEY UPDATE
    company_name  = src.company_name,
    contact_name  = src.contact_name,
    contact_title = src.contact_title,
    address       = src.address,
    city          = src.city,
    region        = src.region,
    postal_code   = src.postal_code,
    country       = src.country,
    continent     = src.continent,
    phone         = src.phone;

-- ---------------------------------------------------------------------
-- dim_product  (products + categories + suppliers flattened)
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_product (
    product_id, product_name, quantity_per_unit, list_unit_price, price_band,
    units_in_stock, units_on_order, reorder_level, is_discontinued, product_status,
    category_id, category_name, category_description,
    supplier_id, supplier_name, supplier_city, supplier_country
)
SELECT * FROM (
    SELECT
        p.productID                                   AS product_id,
        p.productName                                 AS product_name,
        p.quantityPerUnit                             AS quantity_per_unit,
        p.unitPrice                                   AS list_unit_price,
        CASE
            WHEN p.unitPrice < 20 THEN 'Low'
            WHEN p.unitPrice < 50 THEN 'Medium'
            ELSE 'High'
        END                                           AS price_band,
        p.unitsInStock                                AS units_in_stock,
        p.unitsOnOrder                                AS units_on_order,
        p.reorderLevel                                AS reorder_level,
        COALESCE(p.discontinued, 0)                   AS is_discontinued,
        IF(COALESCE(p.discontinued, 0) = 1, 'Discontinued', 'Active') AS product_status,
        p.categoryID                                  AS category_id,
        COALESCE(cat.categoryName, 'Unknown')         AS category_name,
        cat.description                               AS category_description,
        p.supplierID                                  AS supplier_id,
        COALESCE(s.companyName, 'Unknown')            AS supplier_name,
        s.city                                        AS supplier_city,
        s.country                                     AS supplier_country
    FROM stg.products p
    LEFT JOIN stg.categories cat ON cat.categoryID = p.categoryID
    LEFT JOIN stg.suppliers  s   ON s.supplierID   = p.supplierID
) AS src
ON DUPLICATE KEY UPDATE
    product_name         = src.product_name,
    quantity_per_unit    = src.quantity_per_unit,
    list_unit_price      = src.list_unit_price,
    price_band           = src.price_band,
    units_in_stock       = src.units_in_stock,
    units_on_order       = src.units_on_order,
    reorder_level        = src.reorder_level,
    is_discontinued      = src.is_discontinued,
    product_status       = src.product_status,
    category_id          = src.category_id,
    category_name        = src.category_name,
    category_description = src.category_description,
    supplier_id          = src.supplier_id,
    supplier_name        = src.supplier_name,
    supplier_city        = src.supplier_city,
    supplier_country     = src.supplier_country;

-- ---------------------------------------------------------------------
-- dim_employee  (employees + manager + territories/regions flattened)
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_employee (
    employee_id, first_name, last_name, full_name, title, title_of_courtesy,
    birth_date, hire_date, city, country, manager_id, manager_name,
    sales_region, territory_count
)
SELECT * FROM (
    SELECT
        e.employeeID                                  AS employee_id,
        e.firstName                                   AS first_name,
        e.lastName                                    AS last_name,
        CONCAT(e.firstName, ' ', e.lastName)          AS full_name,
        e.title                                       AS title,
        e.titleOfCourtesy                             AS title_of_courtesy,
        DATE(e.birthDate)                             AS birth_date,
        DATE(e.hireDate)                              AS hire_date,
        e.city                                        AS city,
        e.country                                     AS country,
        e.reportsTo                                   AS manager_id,
        COALESCE(CONCAT(m.firstName, ' ', m.lastName), 'No manager') AS manager_name,
        COALESCE(terr.sales_region, 'Unassigned')     AS sales_region,
        COALESCE(terr.territory_count, 0)             AS territory_count
    FROM stg.employees e
    LEFT JOIN stg.employees m ON m.employeeID = e.reportsTo
    LEFT JOIN (
        SELECT et.employeeID,
               MIN(TRIM(r.regionDescription)) AS sales_region,
               COUNT(*)                       AS territory_count
        FROM stg.employee_territories et
        JOIN stg.territories t ON t.territoryID = et.territoryID
        JOIN stg.regions     r ON r.regionID    = t.regionID
        GROUP BY et.employeeID
    ) terr ON terr.employeeID = e.employeeID
) AS src
ON DUPLICATE KEY UPDATE
    first_name        = src.first_name,
    last_name         = src.last_name,
    full_name         = src.full_name,
    title             = src.title,
    title_of_courtesy = src.title_of_courtesy,
    birth_date        = src.birth_date,
    hire_date         = src.hire_date,
    city              = src.city,
    country           = src.country,
    manager_id        = src.manager_id,
    manager_name      = src.manager_name,
    sales_region      = src.sales_region,
    territory_count   = src.territory_count;

-- ---------------------------------------------------------------------
-- dim_shipper
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_shipper (shipper_id, company_name, phone)
SELECT * FROM (
    SELECT
        sh.shipperID   AS shipper_id,
        sh.companyName AS company_name,
        sh.phone       AS phone
    FROM stg.shippers sh
) AS src
ON DUPLICATE KEY UPDATE
    company_name = src.company_name,
    phone        = src.phone;
