-- SA 59579 PERF VARIANT (Play-tested, NOT yet in the portal). Same output as csr_open_bo_req_due_dates.retrieve.TRANSFER.sql.
-- Two changes: (1) base table oe_line instead of the p21_view_oe_line wrapper (the view re-joined inv_mast, oe_hdr,
-- currency_line, supplier, company and two derived tables that this query already joins itself or never reads);
-- (2) dropped three inner joins that only validated a parent row (company, location, currency_hdr) - 0 orphans on Play and on the DW.
-- ship_to inner join KEPT: 1 open order on Play has no ship_to row. Proof: EXCEPT 0/0, 4,845 rows each; reads ~435k -> ~380k (-13%), CPU ~1.8s -> ~1.0s cold.
-- Original left untouched otherwise. Layout: Transfer # right after Disp (ALL: before Sales Location).
----------------------- 
-- Created by Karen Benish
-- April 13, 2016
-- Backorder Management Portal
-- Modified from open_orders_b_disp_v4 
-- Show only the backorders where the order line required date is after the PO ETA date
-- 3/20/2019: Added price family restriction, date_due fallback when item is nonstock
-- 7/22/2016: Modified to show vessel link POs correctly, 
--	AND display multiple PO links to the same order/line combo as multiple rows
----------------------- 
DECLARE @pf AS VARCHAR(20)
SET @pf = (SELECT price_family_id FROM users_ud WHERE id = '<user_id>')

SELECT 
	oe_hdr.customer_id,
	customer.customer_name,
	oe_hdr.ship_to_phone,
	users.name AS order_taker,
	oe_hdr.po_no AS customer_po_no,
	oe_hdr_ud.order_contact,
	oe_hdr.order_no,  
	oe_line.line_no, 
	inv_mast.item_id, 
	inv_mast.item_desc, 
	salesrep.first_name + ' ' + salesrep.last_name AS salesrep_name,
	oe_hdr.order_date,
	oe_line.required_date AS oe_line_required_date,  
	CASE WHEN po_line.date_due IS NOT NULL THEN po_line.date_due
		WHEN il.stockable = 'N' THEN il.next_due_in_po_date
		ELSE NULL
		END AS date_due, 
	COALESCE(
		DATEDIFF(DAY, 
		CAST(CASE WHEN po_line.date_due IS NOT NULL THEN po_line.date_due
			WHEN il.stockable = 'N' THEN il.next_due_in_po_date
			ELSE NULL END AS DATE), 
			CAST(oe_line.required_date AS DATE)), 
		-999999
	) AS compare_eta_to_required,
	DATEDIFF(DAY, CAST(GetDate() AS DATE), CAST(oe_line.required_date AS DATE)) AS compare_req_to_today,
	oe_line.qty_ordered - oe_line.qty_invoiced - oe_line.qty_canceled AS qty_open, 
	oe_line.qty_allocated, 
	oe_line.qty_canceled, 
	inv_mast.base_unit AS qty_unit,
	supplier.supplier_name,
	po_hdr.po_no,
	po_line.qty_ordered AS po_line_qty_ordered,
	oe_hdr.validation_status,
	oe_hdr.packing_basis
	,loc.location_name + ' (' + CAST(loc.location_id AS VARCHAR(5)) + ')' AS sales_location
	,oe_line.disposition
	,xfer.transfer_no
FROM oe_hdr
INNER JOIN oe_line 
	ON oe_line.order_no = oe_hdr.order_no
INNER JOIN inv_mast  
	ON inv_mast.inv_mast_uid = oe_line.inv_mast_uid
LEFT JOIN oe_line_ud
	ON oe_line_ud.order_no = oe_hdr.order_no
	AND oe_line_ud.line_no = oe_line.line_no
INNER JOIN customer  
	ON customer.customer_id = oe_hdr.customer_id 
	AND customer.company_id = oe_hdr.company_id
INNER JOIN users  
	ON users.id = oe_hdr.taker
-- This is flippin' weird.
-- SA 59579: kb_view_oe_line_po replaced by its logic inline (oe_line_po + vessel link). 'P' = PO on the link row;
-- 'V' = vessel receipt line -> po_line (not deleted/cancelled). Same PO / PO line the kb_ view returned.
LEFT JOIN
	oe_line_po AS olp
	LEFT JOIN vessel_receipts_line AS vrl
		ON CONVERT(DECIMAL(19,0), vrl.vessel_receipts_hdr_uid) = olp.po_no
		AND CONVERT(DECIMAL(19,0), vrl.line_no) = olp.po_line_number
		AND olp.connection_type = 'V'
	LEFT JOIN po_line AS vpl
		ON vpl.po_line_uid = vrl.po_line_uid
		AND vpl.delete_flag <> 'Y'
		AND vpl.cancel_flag <> 'Y'
	LEFT JOIN po_hdr
		ON po_hdr.po_no = CASE olp.connection_type WHEN 'V' THEN vpl.po_no ELSE olp.po_no END
	LEFT JOIN po_line
		ON po_line.po_no = CASE olp.connection_type WHEN 'V' THEN vpl.po_no ELSE olp.po_no END
		AND po_line.line_no = CASE olp.connection_type WHEN 'V' THEN vpl.line_no ELSE olp.po_line_number END
	INNER JOIN supplier
		ON supplier.supplier_id = po_hdr.supplier_id

	ON olp.order_number = oe_hdr.order_no
	AND olp.line_number = oe_line.line_no
	AND olp.delete_flag = 'N'
	AND olp.cancel_flag = 'N'
	AND olp.completed = 'N'
	AND olp.connection_type IN ('P','V')
LEFT JOIN oe_line_promise_date  
	ON (oe_line_promise_date.oe_line_uid = oe_line.oe_line_uid)
INNER JOIN ship_to  
	ON oe_hdr.address_id = ship_to.ship_to_id  
	AND oe_hdr.company_id = ship_to.company_id 
LEFT JOIN p21_view_contacts AS salesrep
	ON oe_line_ud.updated_salesrep_id = salesrep.id
LEFT JOIN oe_hdr_ud
	ON oe_hdr_ud.order_no = oe_hdr.order_no
LEFT JOIN p21_view_inv_loc AS il
	ON il.inv_mast_uid = oe_line.inv_mast_uid AND il.location_id = oe_hdr.location_id
	AND il.company_id = oe_hdr.company_id
LEFT JOIN p21_view_location AS loc
	ON loc.location_id = oe_hdr.location_id

LEFT JOIN asi_view_oe_line_transfer AS xfer
	ON xfer.order_no = oe_hdr.order_no
	AND xfer.line_no = oe_line.line_no
	AND oe_line.disposition = 'T'

WHERE 
	( oe_line.delete_flag = 'N' ) 
	AND ( oe_line.cancel_flag = 'N' ) 
	AND ( oe_line.complete = 'N') 
	AND oe_line.parent_oe_line_uid = '0'
	AND ( oe_hdr.rma_flag = 'N' ) 
	AND ( oe_hdr.projected_order = 'N' )  
	-- Show only backorders make orders and specials
	AND oe_line.disposition IN ('B', 'M', 'S', 'H','T')
	-- Show only non-samples, no board
	AND COALESCE(inv_mast.class_id2,'') NOT IN ('SAMPLES','BOARD')
	-- Omits orders placed by Warehouse and Purchasing department users
	AND users.role_uid NOT IN (6,5)
	AND (@pf IS NULL OR oe_line.price_family_uid = CASE ISNULL(@pf,'') WHEN 'CCS' THEN 3 WHEN 'DEFAULT' THEN 2 END)

ORDER BY
	COALESCE(
		DATEDIFF(DAY, 
		CAST(CASE WHEN po_line.date_due IS NOT NULL THEN po_line.date_due
			WHEN il.stockable = 'N' THEN il.next_due_in_po_date
			ELSE NULL END AS DATE), 
			CAST(oe_line.required_date AS DATE)), 
		-999999
	) ASC,
	DATEDIFF(DAY, CAST(GetDate() AS DATE), CAST(oe_line.required_date AS DATE)) ASC,
	oe_line.required_date ASC
