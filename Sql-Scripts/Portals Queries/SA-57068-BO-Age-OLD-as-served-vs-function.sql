-- =============================================================================
-- SA-57068-BO-Age-OLD-as-served-vs-function.sql
-- PURPOSE: look at the BO AGE OLD portal query in SSMS (the slow widget, 11/11).
--
-- WHERE TO RUN: asdwdb01.ahi.local, database P21 (data warehouse = last night's restore of Prod,
--   no load on Prod, per standing rule). Turn on Include Actual Execution Plan (Ctrl+M) first.
--   Running it on Prod does exactly what the widget does: 83-159 s, ~2.5M reads, ~75 s CPU (11/11 plan cache).
--
-- WHAT IS HERE
--   1. The query EXACTLY as the portal sends it (purchasing_open_BO_age_old.srd, retrieve=;
--      P21 swaps '<user_id>' for the login, here @user_id). Result goes to #old.
--   2. dbo.asi_fn_purchasing_open_bo_age (same columns, same order). Result -> #new.
--      !! It is NOT a replacement for BO AGE OLD. It is the 4-30 day band (V1: last 30 days, age > 4).
--      BO AGE OLD is the 30-60 day band (last 60 days, age > 29). Tested on the DW 11/11 for CPOLAK:
--      old 7 rows, function 49 rows, no overlap. A 30-60 version of the function still has to be built.
--   3. EXCEPT both ways + row counts. Expect the two lists to differ until a 30-60 function exists;
--      then re-point section 2 at it and this becomes the equivalence proof.
--
-- WHERE THE OLD QUERY SPENDS ITS TIME (to confirm in the plan)
--   - kb_view_open_orders (kb_ view, retirement list)
--   - p21_view_audit_trail_oe_hdr_1319 filtered only by date_created and new_value = 'B' (audit_trail ~171M rows)
--   - the buyer filter is the LAST WHERE line, so every buyer's rows are built first, then thrown away.
--     User with no contact_id (ISLAND2, ADMIN): @buyer_id = '%' -> work done, ~0 rows returned.
--   - BO AGE OLD = rows backordered 30-60 days (DATEDIFF > 29 within the last 60 days).
-- =============================================================================

DECLARE @user_id VARCHAR(30) = 'CPOLAK';      -- <<< edit: CPOLAK (29813) returns rows; ISLAND2 returns 0 but costs the same

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- ---------- 1. OLD: query as served by the portal ----------
DECLARE @buyer_id AS VARCHAR(7)
SET @buyer_id = (SELECT ISNULL(contact_id, '%') FROM p21_view_users WHERE id =  @user_id)


--build tempdb for oe_lines on BO
;WITH item_cte (buyer_id, buyer, order_no, source_loc_id, inv_mast_uid, item_id, line_no, disposition, order_qty_bo, total_bo, on_hand, po, xfer, net_avail, uom)

AS (

	SELECT 
		loc.buyer_id
		, loc.buyer
		, k.order_no
		, ol.source_loc_id
		, k.inv_mast_uid
		, k.item_id
		, k.line_no
		, k.disposition
		, k.qty_open - k.qty_allocated - ol.qty_on_pick_tickets order_qty_bo
		, loc.qty_bo total_bo
		, loc.qty_on_hand on_hand
		, ISNULL(loc.qty_po,0) po
		, ISNULL(loc.qty_xfer_in,0) xfer
		, ISNULL(loc.net_avail,0) net_avail
		, m.base_unit uom
	FROM kb_view_open_orders k
		INNER JOIN p21_view_inv_mast m 
			on k.inv_mast_uid = m.inv_mast_uid
		INNER JOIN p21_view_oe_line ol
			on k.order_no = ol.order_no
				AND k.line_no = ol.line_no
		
		LEFT JOIN (
					SELECT
						l.location_id
						,l.inv_mast_uid
						,l.qty_on_hand qty_on_hand
						,l.qty_allocated qty_allocated
						,l.qty_backordered qty_bo
						,l.qty_reserved_due_in
						,ISNULL(qty_quarantined,0) qty_quarantined
						,l.qty_in_transit -l.qty_reserved_due_in qty_xfer_in
						,l.order_quantity qty_po
						,ISNULL(qty_pending,0) qty_pending
						,l.qty_on_hand - l.qty_allocated - l.qty_backordered  - l.qty_reserved_due_in - ISNULL(qty_quarantined,0) + ISNULL(pending.qty_pending,0) + l.qty_in_transit + l.order_quantity net_avail
						, c.id buyer_id
						, c.contact_name buyer
					FROM p21_view_inv_loc l 
						LEFT JOIN p21_view_inv_loc_stock_status s
							ON l.location_id = s.location_id
								AND l.inv_mast_uid = s.inv_mast_uid
						INNER JOIN p21_view_inventory_supplier sup
							ON sup.inv_mast_uid = l.inv_mast_uid
						INNER JOIN p21_view_inventory_supplier_x_loc sl
							ON sl.inventory_supplier_uid = sup.inventory_supplier_uid
								AND sl.location_id = l.location_id
								AND sl.primary_supplier = 'y'
						INNER JOIN p21_view_supplier supplier
							ON sup.supplier_id = supplier.supplier_id
						LEFT JOIN p21_view_contacts c
							ON supplier.buyer_id = c.id
						LEFT JOIN (
									SELECT
										l.source_loc_id loc_id
										, l.inv_mast_uid
										, l.item_id
										, SUM(l.qty_ordered - l.qty_allocated - l.qty_on_pick_tickets - l.qty_invoiced - l.qty_canceled) qty_pending
									FROM p21_view_oe_line l 
										INNER JOIN p21_view_oe_hdr h 
											ON l.order_No = h.order_no
										INNER JOIN p21_view_inv_loc loc
											ON l.source_loc_id = loc.location_id
												AND l.inv_mast_uid = loc.inv_mast_uid
									WHERE
										(	loc.stockable = 'n' AND h.validation_status = 'Hold' AND l.complete = 'n' 
											AND ISNULL(l.product_group_id,'') NOT IN ('ocharge','samples') AND l.disposition = 'B'
										) OR (
											h.approved = 'n' AND l.delete_flag = 'n' AND l.complete = 'n' 
											AND ISNULL(l.product_group_id,'') NOT IN ('ocharge','samples') AND l.disposition = 'B'
										)
							

									GROUP BY
										l.source_loc_id
										, l.inv_mast_uid
										, l.item_id
									) pending
							ON l.location_id = pending.loc_id
								AND l.inv_mast_uid = pending.inv_mast_uid
								) loc
			ON ol.source_loc_id = loc.location_id
				AND ol.inv_mast_uid = loc.inv_mast_uid
		
	WHERE
		k.disposition = 'B'
		AND ISNULL(m.default_product_group,'') not in ('samples', 'ocharge')
	) 


SELECT
	buyer
	, order_no
	, item_cte.line_no
	, item_cte.source_loc_id loc_id
	, item_id
	, FORMAT(order_qty_bo,'N2') order_qty_bo
	, FORMAT(total_bo, 'N2') total_bo
	, CAST(a.date_created AS DATE) bo_date
	, FORMAT(on_hand, 'N2') on_hand
	, FORMAT(po, 'N2') po
	, FORMAT(xfer, 'N2') xfer
	, FORMAT(net_avail, 'N2') net_avail
	, uom
INTO #old
FROM item_cte
	INNER JOIN (
				SELECT	
					key1_value
					,line_no
					,new_value
					,MAX(audit_trail_uid) audit_uid
					,MAX(date_created) date_created
				FROM p21_view_audit_trail_oe_hdr_1319
				WHERE
					new_value = 'B'
					and date_created between DATEADD(dd, -60, DATEDIFF(dd, 0, GETDATE())) and DATEADD(dd, -0, DATEDIFF(dd, 0, GETDATE()))
					
				GROUP BY 
					key1_value
					,line_no
					,new_value
					
				) a
		ON item_cte.order_no = a.key1_value
			AND item_cte.line_no = a.line_no
			AND item_cte.disposition = a.new_value
			  
WHERE
	net_avail < 0
	AND DATEDIFF(DAY, a.date_created, GETDATE()) > 29
	AND (buyer_id = @buyer_id OR buyer_id IS NULL OR (buyer_id IS NOT NULL AND @buyer_id IS NULL))
ORDER BY 
	a.date_created;

-- ---------- 2. NEW: replacement function ----------
SELECT * INTO #new FROM dbo.asi_fn_purchasing_open_bo_age(@user_id);   -- V1 = 4-30 band: differs on purpose. Use _30_60 once it exists in this database.

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;

-- ---------- 3. Equivalence ----------
SELECT (SELECT COUNT(*) FROM #old) AS old_rows, (SELECT COUNT(*) FROM #new) AS new_rows;
SELECT 'in OLD, not NEW' AS diff, * FROM (SELECT * FROM #old EXCEPT SELECT * FROM #new) d;
SELECT 'in NEW, not OLD' AS diff, * FROM (SELECT * FROM #new EXCEPT SELECT * FROM #old) d;

DROP TABLE #old, #new;
