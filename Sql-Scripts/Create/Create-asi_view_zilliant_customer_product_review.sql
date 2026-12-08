/*
  asi_view_zilliant_customer_product_review   -- TEST / REVIEW VIEW for Jossy (12/8/2026). NOT the final name. Dev only.
  Jossy's layout: ONE row per customer, one column per product (commission class) holding the salesrep NAME
  (first + last from dbo.contacts) or NULL. No email, no RSM/ROM.

  Columns: corporate_id, customer_id, customer_name, customer_status, board, flooring_bag_1,
           flooring_bag_2_ceramic_tile, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate

  STANDALONE: does not read dbo.asi_view_zilliant_customer, so the approved customer view stays as it was
  (Create-asi_view_zilliant_customer.sql, no product columns). Same customer population as that view (active customer in
  an active SR* territory), so the row count matches it.
  Rep rules: 1090 (unassigned), 38888 (conflict) and blank = NULL. If a mapped rep has no name on contacts the rep id is
  shown instead (never silently NULL) - see CHECK 3.
  Classes = the 7 with active rows on Dev (12/7): BOARD, BAG1, BAG2, BAG3, PADDING, SUPPLIES, LAMINATE. A new class needs a new column (CHECK 2).
  Where: P21Dev ONLY, SSMS, never the DW. Rollback: DROP VIEW dbo.asi_view_zilliant_customer_product_review;
  No kb_/js_/ds_ objects.
*/
CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer_product_review
AS
WITH prod AS (
    -- one row per customer; no duplicate active customer+class rows (DW check 10/28), so MAX() picks the single value
    SELECT cc.customer_id,
           MAX(CASE WHEN cc.commission_class_id = 'BOARD'    THEN r.rep_name END) AS board,
           MAX(CASE WHEN cc.commission_class_id = 'BAG1'     THEN r.rep_name END) AS flooring_bag_1,
           MAX(CASE WHEN cc.commission_class_id = 'BAG2'     THEN r.rep_name END) AS flooring_bag_2_ceramic_tile,
           MAX(CASE WHEN cc.commission_class_id = 'BAG3'     THEN r.rep_name END) AS flooring_bag_3_commercial,
           MAX(CASE WHEN cc.commission_class_id = 'PADDING'  THEN r.rep_name END) AS padding,
           MAX(CASE WHEN cc.commission_class_id = 'SUPPLIES' THEN r.rep_name END) AS supplies_bag_1,
           MAX(CASE WHEN cc.commission_class_id = 'LAMINATE' THEN r.rep_name END) AS surfacing_laminate
    FROM dbo.asi_table_customer_comclass_salesrep cc
    CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(cc.salesrep_id)), '') AS rep_id) x
    CROSS APPLY (SELECT CASE WHEN x.rep_id IN ('1090', '38888') THEN NULL ELSE x.rep_id END AS rep_id) rid
    LEFT JOIN dbo.contacts sr ON sr.id = rid.rep_id
    CROSS APPLY (SELECT COALESCE(NULLIF(LTRIM(RTRIM(ISNULL(sr.first_name, '') + ' ' + ISNULL(sr.last_name, ''))), ''), rid.rep_id) AS rep_name) r
    WHERE cc.row_status_flag = 704
    GROUP BY cc.customer_id
)
SELECT ad.corp_address_id                               AS corporate_id,
       c.customer_id,
       c.customer_name,
       CASE WHEN c.delete_flag = 'N' THEN 704 ELSE 700 END AS customer_status,   -- 704 Active / 700 Inactive
       prod.board, prod.flooring_bag_1, prod.flooring_bag_2_ceramic_tile, prod.flooring_bag_3_commercial,
       prod.padding, prod.supplies_bag_1, prod.surfacing_laminate
FROM dbo.customer c
JOIN dbo.territory_x_customer txc ON txc.customer_id = c.customer_id AND txc.row_status_flag = 704
JOIN dbo.territory t              ON t.territory_uid = txc.territory_uid AND t.row_status_flag = 704
                                 AND t.territory_id LIKE 'SR%'
LEFT JOIN dbo.address ad          ON ad.id = c.customer_id   -- corp_address_id lives on address
LEFT JOIN prod                    ON prod.customer_id = c.customer_id
WHERE c.delete_flag = 'N';
GO
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO p21_application_role;
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO PxxiUser;
GO

/* ===== CHECKS (Dev, read-only) ==========================================================================
-- 1) Same customers as the approved view (both queries must return 0 rows; the live view must be the approved one):
SELECT customer_id, corporate_id, customer_name, customer_status FROM dbo.asi_view_zilliant_customer
EXCEPT SELECT customer_id, corporate_id, customer_name, customer_status FROM dbo.asi_view_zilliant_customer_product_review;
SELECT customer_id, corporate_id, customer_name, customer_status FROM dbo.asi_view_zilliant_customer_product_review
EXCEPT SELECT customer_id, corporate_id, customer_name, customer_status FROM dbo.asi_view_zilliant_customer;
SELECT (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review) AS review_rows,
       (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer)                AS approved_view_rows;
-- 2) Active classes with no column (expect 0 rows):
SELECT commission_class_id, COUNT(*) n FROM dbo.asi_table_customer_comclass_salesrep
WHERE row_status_flag = 704 AND commission_class_id NOT IN ('BOARD','BAG1','BAG2','BAG3','PADDING','SUPPLIES','LAMINATE')
GROUP BY commission_class_id;
-- 3) Reps shown as an id because contacts has no name (should be few; each is a data gap in contacts):
SELECT 'board' AS col, board AS val, COUNT(*) n FROM dbo.asi_view_zilliant_customer_product_review WHERE board NOT LIKE '%[A-Za-z]%' GROUP BY board
UNION ALL SELECT 'flooring_bag_1', flooring_bag_1, COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review WHERE flooring_bag_1 NOT LIKE '%[A-Za-z]%' GROUP BY flooring_bag_1
UNION ALL SELECT 'flooring_bag_3_commercial', flooring_bag_3_commercial, COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review WHERE flooring_bag_3_commercial NOT LIKE '%[A-Za-z]%' GROUP BY flooring_bag_3_commercial
UNION ALL SELECT 'padding', padding, COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review WHERE padding NOT LIKE '%[A-Za-z]%' GROUP BY padding
UNION ALL SELECT 'supplies_bag_1', supplies_bag_1, COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review WHERE supplies_bag_1 NOT LIKE '%[A-Za-z]%' GROUP BY supplies_bag_1
UNION ALL SELECT 'surfacing_laminate', surfacing_laminate, COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review WHERE surfacing_laminate NOT LIKE '%[A-Za-z]%' GROUP BY surfacing_laminate;
-- 4) Sample: Jay Henges 1020310 = flooring_bag_1 Jeff Haupt; bag_3 / padding / supplies_bag_1 Andrew Thuston; others NULL
SELECT * FROM dbo.asi_view_zilliant_customer_product_review WHERE customer_id = 1020310;
=========================================================================================================== */
