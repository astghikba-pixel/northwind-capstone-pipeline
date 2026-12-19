-- =====================================================================
-- 02_create_staging.sql
-- 1:1 raw staging tables inside the stg schema.
-- Column names are kept EXACTLY as in the source CSV files and the data
-- types mirror the original Northwind OLTP types. No keys between tables,
-- no derived columns, no renaming: staging is a raw landing zone.
-- The loader (src/stage_raw_data.py) truncates and reloads these tables
-- on every run, so staging is always an exact copy of the source.
-- =====================================================================

CREATE TABLE IF NOT EXISTS stg.categories (
    categoryID      INT            NOT NULL,
    categoryName    VARCHAR(50)    NULL,
    description     TEXT           NULL,
    picture         LONGTEXT       NULL,
    PRIMARY KEY (categoryID)
);

CREATE TABLE IF NOT EXISTS stg.customers (
    customerID      VARCHAR(10)    NOT NULL,
    companyName     VARCHAR(100)   NULL,
    contactName     VARCHAR(60)    NULL,
    contactTitle    VARCHAR(60)    NULL,
    address         VARCHAR(120)   NULL,
    city            VARCHAR(50)    NULL,
    region          VARCHAR(50)    NULL,
    postalCode      VARCHAR(20)    NULL,
    country         VARCHAR(50)    NULL,
    phone           VARCHAR(30)    NULL,
    fax             VARCHAR(30)    NULL,
    PRIMARY KEY (customerID)
);

CREATE TABLE IF NOT EXISTS stg.employees (
    employeeID      INT            NOT NULL,
    lastName        VARCHAR(50)    NULL,
    firstName       VARCHAR(50)    NULL,
    title           VARCHAR(60)    NULL,
    titleOfCourtesy VARCHAR(25)    NULL,
    birthDate       DATETIME       NULL,
    hireDate        DATETIME       NULL,
    address         VARCHAR(120)   NULL,
    city            VARCHAR(50)    NULL,
    region          VARCHAR(50)    NULL,
    postalCode      VARCHAR(20)    NULL,
    country         VARCHAR(50)    NULL,
    homePhone       VARCHAR(30)    NULL,
    extension       VARCHAR(10)    NULL,
    photo           LONGTEXT       NULL,
    notes           TEXT           NULL,
    reportsTo       INT            NULL,
    photoPath       VARCHAR(255)   NULL,
    PRIMARY KEY (employeeID)
);

CREATE TABLE IF NOT EXISTS stg.employee_territories (
    employeeID      INT            NOT NULL,
    territoryID     VARCHAR(20)    NOT NULL,
    PRIMARY KEY (employeeID, territoryID)
);

CREATE TABLE IF NOT EXISTS stg.order_details (
    orderID         INT            NOT NULL,
    productID       INT            NOT NULL,
    unitPrice       DECIMAL(19,4)  NULL,
    quantity        SMALLINT       NULL,
    discount        DECIMAL(5,4)   NULL,
    PRIMARY KEY (orderID, productID)
);

CREATE TABLE IF NOT EXISTS stg.orders (
    orderID         INT            NOT NULL,
    customerID      VARCHAR(10)    NULL,
    employeeID      INT            NULL,
    orderDate       DATETIME       NULL,
    requiredDate    DATETIME       NULL,
    shippedDate     DATETIME       NULL,
    shipVia         INT            NULL,
    freight         DECIMAL(19,4)  NULL,
    shipName        VARCHAR(100)   NULL,
    shipAddress     VARCHAR(120)   NULL,
    shipCity        VARCHAR(50)    NULL,
    shipRegion      VARCHAR(50)    NULL,
    shipPostalCode  VARCHAR(20)    NULL,
    shipCountry     VARCHAR(50)    NULL,
    PRIMARY KEY (orderID)
);

CREATE TABLE IF NOT EXISTS stg.products (
    productID       INT            NOT NULL,
    productName     VARCHAR(100)   NULL,
    supplierID      INT            NULL,
    categoryID      INT            NULL,
    quantityPerUnit VARCHAR(50)    NULL,
    unitPrice       DECIMAL(19,4)  NULL,
    unitsInStock    SMALLINT       NULL,
    unitsOnOrder    SMALLINT       NULL,
    reorderLevel    SMALLINT       NULL,
    discontinued    TINYINT        NULL,
    PRIMARY KEY (productID)
);

CREATE TABLE IF NOT EXISTS stg.regions (
    regionID          INT          NOT NULL,
    regionDescription VARCHAR(50)  NULL,
    PRIMARY KEY (regionID)
);

CREATE TABLE IF NOT EXISTS stg.shippers (
    shipperID       INT            NOT NULL,
    companyName     VARCHAR(100)   NULL,
    phone           VARCHAR(30)    NULL,
    PRIMARY KEY (shipperID)
);

CREATE TABLE IF NOT EXISTS stg.suppliers (
    supplierID      INT            NOT NULL,
    companyName     VARCHAR(100)   NULL,
    contactName     VARCHAR(60)    NULL,
    contactTitle    VARCHAR(60)    NULL,
    address         VARCHAR(120)   NULL,
    city            VARCHAR(50)    NULL,
    region          VARCHAR(50)    NULL,
    postalCode      VARCHAR(20)    NULL,
    country         VARCHAR(50)    NULL,
    phone           VARCHAR(30)    NULL,
    fax             VARCHAR(30)    NULL,
    homePage        TEXT           NULL,
    PRIMARY KEY (supplierID)
);

CREATE TABLE IF NOT EXISTS stg.territories (
    territoryID          VARCHAR(20)  NOT NULL,
    territoryDescription VARCHAR(60)  NULL,
    regionID             INT          NULL,
    PRIMARY KEY (territoryID)
);
