/*
  Check-asi_view_zilliant_customer-product-migration.sql   (read-only except TEMP tables; run on P21Dev, then P21BusinessRules)
  Proves the product-name columns change NOTHING in the existing 20 columns and measures the cost.
  Use ONE SSMS query window for all three steps (the #before table lives only in that session).
  Never the DW. Do not close the window between steps.

  STEP 1  (before the deploy)   - snapshot the current view + its reads
  STEP 2  (deploy)              - run Create-asi_view_zilliant_customer.sql in a separate window, same database
  STEP 3  (after the deploy)    - EXCEPT both ways + reads + sample + data gaps
*/

-- ===== STEP 1: BEFORE ====================================================================================
SELECT DB_NAME() AS database_name;      -- confirm P21Dev / P21BusinessRules
SET STATISTICS IO ON; SET STATISTICS TIME ON;
SELECT * INTO #before FROM dbo.asi_view_zilliant_customer;       -- note "logical reads" per table + CPU time
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
SELECT COUNT(*) AS rows_before FROM #before;
GO

-- ===== STEP 2: run Create-asi_view_zilliant_customer.sql (other window), then come back here ============

-- ===== STEP 3: AFTER (same window as step 1) =============================================================
-- 3a) Existing columns unchanged: both queries must return 0 rows
SELECT * FROM #before
EXCEPT
SELECT corporate_id, customer_id, customer_name, class_1id, class_2id, class_3id, class_4id, class_5id, home_branch,
       sales_region_id, sales_region_desc, rsm_name, rsm_user_id, rsm_email, rom_name, rom_user_id, rom_email,
       ops_region, account_type, customer_status
FROM dbo.asi_view_zilliant_customer;

SELECT corporate_id, customer_id, customer_name, class_1id, class_2id, class_3id, class_4id, class_5id, home_branch,
       sales_region_id, sales_region_desc, rsm_name, rsm_user_id, rsm_email, rom_name, rom_user_id, rom_email,
       ops_region, account_type, customer_status
FROM dbo.asi_view_zilliant_customer
EXCEPT
SELECT * FROM #before;

-- 3b) Row count unchanged (expect Dev 50,146; BRR 50,209) and no customer repeated by the new join
SELECT (SELECT COUNT(*) FROM #before) AS rows_before, (SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer) AS rows_after;

-- 3c) Reads after (compare with step 1; run each SELECT INTO twice, the first run can be a cold cache)
SET STATISTICS IO ON; SET STATISTICS TIME ON;
SELECT * INTO #after FROM dbo.asi_view_zilliant_customer;
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;

-- 3d) Sample: Jay Henges 1020310 = flooring_bag_1 Jeff Haupt; flooring_bag_3_commercial / padding / supplies_bag_1 Andrew Thuston; others NULL
SELECT customer_id, customer_name, board, flooring_bag_1, flooring_bag_2_ceramic_tile, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate
FROM dbo.asi_view_zilliant_customer WHERE customer_id = 1020310;

-- 3e) Data gaps: active classes with no column (expect 0 rows)
SELECT commission_class_id, COUNT(*) n FROM dbo.asi_table_customer_comclass_salesrep
WHERE row_status_flag = 704 AND commission_class_id NOT IN ('BOARD','BAG1','BAG2','BAG3','PADDING','SUPPLIES','LAMINATE')
GROUP BY commission_class_id;

-- 3f) Reps shown as an id because contacts has no name (should be few; each is a gap to fix in contacts)
SELECT 'board' col, board val, COUNT(*) n FROM #after WHERE board NOT LIKE '%[A-Za-z]%' GROUP BY board
UNION ALL SELECT 'flooring_bag_1', flooring_bag_1, COUNT(*) FROM #after WHERE flooring_bag_1 NOT LIKE '%[A-Za-z]%' GROUP BY flooring_bag_1
UNION ALL SELECT 'flooring_bag_2_ceramic_tile', flooring_bag_2_ceramic_tile, COUNT(*) FROM #after WHERE flooring_bag_2_ceramic_tile NOT LIKE '%[A-Za-z]%' GROUP BY flooring_bag_2_ceramic_tile
UNION ALL SELECT 'flooring_bag_3_commercial', flooring_bag_3_commercial, COUNT(*) FROM #after WHERE flooring_bag_3_commercial NOT LIKE '%[A-Za-z]%' GROUP BY flooring_bag_3_commercial
UNION ALL SELECT 'padding', padding, COUNT(*) FROM #after WHERE padding NOT LIKE '%[A-Za-z]%' GROUP BY padding
UNION ALL SELECT 'supplies_bag_1', supplies_bag_1, COUNT(*) FROM #after WHERE supplies_bag_1 NOT LIKE '%[A-Za-z]%' GROUP BY supplies_bag_1
UNION ALL SELECT 'surfacing_laminate', surfacing_laminate, COUNT(*) FROM #after WHERE surfacing_laminate NOT LIKE '%[A-Za-z]%' GROUP BY surfacing_laminate;

-- 3g) Same answer as the standalone test view (Dev only; the test view should be dropped after the migration): 0 rows
-- SELECT customer_id, board, flooring_bag_1, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate FROM #after
-- EXCEPT SELECT customer_id, board, flooring_bag_1, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate FROM dbo.asi_view_zilliant_customer_product_review;

DROP TABLE #before; DROP TABLE #after;
