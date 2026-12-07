/*
  asi_view_zilliant_customer_product_review   -- REVIEW COPY for Jossy (12/7/2026). NOT the final name.
  Narrow layout Jossy asked for: customer columns + one column per product (commission class), each holding the
  salesrep id or NULL. One row per customer. No email, no RSM/ROM.

  Columns: corporate_id, customer_id, customer_name, customer_status, board, flooring_bag_1,
           flooring_bag_2_ceramic_tile, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate

  Reads dbo.asi_view_zilliant_customer, so it needs the 12/7 version of that view (the one with the product columns,
  Create-asi_view_zilliant_customer.sql) on the same database. Same rows, same rules (1090 / 38888 / blank = NULL).
  Replaces the earlier per-class-row draft of this view (CREATE OR ALTER overwrites it).
  Where: P21Dev ONLY, SSMS, never the DW. Rollback: DROP VIEW dbo.asi_view_zilliant_customer_product_review;
*/
CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer_product_review
AS
SELECT v.corporate_id,
       v.customer_id,
       v.customer_name,
       v.customer_status,
       v.board,
       v.flooring_bag_1,
       v.flooring_bag_2_ceramic_tile,
       v.flooring_bag_3_commercial,
       v.padding,
       v.supplies_bag_1,
       v.surfacing_laminate
FROM dbo.asi_view_zilliant_customer v;
GO
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO p21_application_role;
GRANT SELECT ON dbo.asi_view_zilliant_customer_product_review TO PxxiUser;
GO
-- Check: same row count as the live view, and the sample customer (1020310: flooring_bag_1 1033, bag_3 / padding / supplies 1065)
-- SELECT (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer_product_review) AS review_rows, (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer) AS live_rows;
-- SELECT * FROM dbo.asi_view_zilliant_customer_product_review WHERE customer_id = 1020310;
