/*
  asi_view_zilliant_customer_product_review   -- REVIEW COPY for Jossy (12/4/2026). NOT the final name.
  Ask (Jossy 12/2): add PRODUCT to the Zilliant customer view, like the sales rep detail in Customer Maintenance
  (commission class -> sales rep). This is a draft so he can look at real rows before the grain is decided.

  What it is
   - Every column of dbo.asi_view_zilliant_customer (RSM, ROM, corporate id, account type, ...) PLUS the product columns.
   - Grain: one row per customer x ASSIGNED commission class. A customer with no active class mapping keeps ONE row with
     NULL product columns, so no customer disappears. RSM / ROM / account type repeat on each class row.
   - Product = commission class (asi_table_customer_comclass_salesrep, row_status_flag 704). NOT confirmed with Jossy.
   - Reads dbo.asi_view_zilliant_customer, so the customer-level logic lives in one place and the two cannot drift.
     (The final version would be one standalone view; for review this is simpler and safe.)
   - Unassigned classes (the Customer Maintenance grid shows them as "(unassigned)") are NOT listed - that would be
     far more rows. Jossy decides. Sentinel rep 1090 ("unassigned") is returned as-is and flagged in product_rep_status.
   - The grid's Sales Manager column is left out: it reads kb_table_sales_manager_values_all (kb_ object) via
     asi_view_salesrep_division_manager. Add only if Jossy asks.
   - No kb_ / js_ / ds_ objects used.

  Where: P21Dev ONLY, in SSMS, never the DW (wiped nightly). The live view is not touched.
  Needs asi_view_zilliant_customer on the same database (Dev has the 12/2 version: corporate_id from address).
  Rollback: DROP VIEW dbo.asi_view_zilliant_customer_product_review;
*/
CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer_product_review
AS
SELECT v.*,
       cc.commission_class_id                       AS product_class_id,
       ic.commission_class_desc                     AS product_class_desc,
       NULLIF(LTRIM(RTRIM(cc.salesrep_id)), '')     AS product_rep_id,
       LTRIM(RTRIM(ISNULL(sr.first_name, '') + ' ' + ISNULL(sr.last_name, ''))) AS product_rep_name,
       sr.email_address                             AS product_rep_email,
       CASE WHEN cc.customer_id IS NULL                              THEN NULL            -- customer has no class mapping
            WHEN NULLIF(LTRIM(RTRIM(cc.salesrep_id)), '') IS NULL    THEN 'NO REP'
            WHEN cc.salesrep_id IN ('1090', '38888')                 THEN 'UNASSIGNED/CONFLICT SENTINEL'
            WHEN sr.id IS NULL                                       THEN 'REP NOT IN CONTACTS'
            WHEN NULLIF(LTRIM(RTRIM(sr.email_address)), '') IS NULL  THEN 'NO EMAIL'
            ELSE 'OK' END                           AS product_rep_status
FROM dbo.asi_view_zilliant_customer v
LEFT JOIN dbo.asi_table_customer_comclass_salesrep cc
       ON cc.customer_id = v.customer_id AND cc.row_status_flag = 704
LEFT JOIN dbo.item_commission_class ic ON ic.commission_class_id = cc.commission_class_id
LEFT JOIN dbo.contacts sr              ON sr.id = cc.salesrep_id;
GO
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO p21_application_role;
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO PxxiUser;
GO

/* ===== CHECKS (run on Dev after the CREATE; read-only) ===================================================

-- 1) Customer-level rows must match the live view exactly (both queries must return 0 rows).
--    The review view only ADDS product columns; collapsing it back to one row per customer must equal the live view.
SELECT customer_id, corporate_id, sales_region_id, rsm_name, rom_name, account_type FROM dbo.asi_view_zilliant_customer
EXCEPT
SELECT customer_id, corporate_id, sales_region_id, rsm_name, rom_name, account_type FROM dbo.asi_view_zilliant_customer_product_review;

SELECT customer_id, corporate_id, sales_region_id, rsm_name, rom_name, account_type FROM dbo.asi_view_zilliant_customer_product_review
EXCEPT
SELECT customer_id, corporate_id, sales_region_id, rsm_name, rom_name, account_type FROM dbo.asi_view_zilliant_customer;

-- 2) Size and shape: rows vs customers, and how many customers have no class mapping.
SELECT COUNT(*)                                              AS rows_in_review,
       COUNT(DISTINCT customer_id)                           AS customers,
       SUM(CASE WHEN product_class_id IS NULL THEN 1 ELSE 0 END) AS customers_no_mapping,
       (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer) AS rows_in_live_view
FROM dbo.asi_view_zilliant_customer_product_review;

-- 3) Duplicates: one row per customer x class (expect 0 rows).
SELECT customer_id, product_class_id, COUNT(*) n
FROM dbo.asi_view_zilliant_customer_product_review
WHERE product_class_id IS NOT NULL
GROUP BY customer_id, product_class_id HAVING COUNT(*) > 1;

-- 4) What Jossy will want to know: product rep quality.
SELECT product_rep_status, COUNT(*) n
FROM dbo.asi_view_zilliant_customer_product_review
GROUP BY product_rep_status ORDER BY n DESC;

-- 5) A sample like the Customer Maintenance grid: pick a customer with several classes (Jay Henges 1020310 had BAG1 / BAG3 / PADDING / SUPPLIES).
SELECT customer_id, customer_name, product_class_id, product_class_desc, product_rep_id, product_rep_name, product_rep_status, rsm_name, rom_name
FROM dbo.asi_view_zilliant_customer_product_review
WHERE customer_id = 1020310
ORDER BY product_class_desc;
=========================================================================================================== */
