----------------------- 
-- Created by Karen Benish
-- May 27, 2016
-- Shows all order lines with disposition backorder 
--	includes linked POs, all credit status orders
-- Includes everything except item class 2 of samples
-- 20261022 SA 57563 add po_writer (PO Writer = requested_by of the linked PO, p21_view_po_hdr) as the LAST column,
--          next to buyer (Buyer from Supplier Maintenance, Purchase tab). Blank when the line has no PO. New column goes last so positions do not shift.
-- 20261022 SA 57563 replaced kb_view_oe_line_po (olp/vrl/vpl joins below, same vessel-receipt logic) and kb_view_carrier (carr) with direct joins.
-----------------------
----------------------- 
SELECT p21_view_oe_hdr.customer_id
	,p21_view_customer.customer_name
	,p21_view_oe_line.source_loc_id AS source_loc
	,p21_view_inv_loc.product_group_id AS prod_group
	,p21_view_inv_mast.class_id1 AS mfg
	,p21_view_oe_hdr.order_no
	,p21_view_oe_line.line_no
	,p21_view_oe_hdr.validation_status AS ord_status
	,COALESCE(CAST(CASE olp.connection_type WHEN 'V' THEN vpl.po_no ELSE olp.po_no END AS VARCHAR), '') AS po_no
	,p21_view_inv_mast.track_lots
	,p21_view_oe_line.item_id
	,p21_view_inv_mast.item_desc
	,p21_view_oe_line.qty_ordered
	,p21_view_oe_line.qty_allocated
--	,p21_view_oe_line.qty_canceled
--	,p21_view_oe_line.qty_invoiced
	,p21_view_inv_loc.qty_on_hand AS qty_on_hand_at_loc
	,total_inv_loc.total_qty_on_hand
	,COALESCE((SELECT SUM(po_l.qty_ordered) AS qty_ordered FROM p21_view_po_hdr AS po_h  
		LEFT JOIN p21_view_po_line AS po_l ON po_h.po_no = po_l.po_no AND po_l.complete = 'N' AND po_l.delete_flag <> 'Y'
		LEFT JOIN p21_view_inv_mast AS inv_m ON po_l.item_id = inv_m.item_id AND inv_m.delete_flag <> 'Y'
		WHERE po_h.complete = 'N' AND po_h.po_type <> 'Q' AND inv_m.item_id = p21_view_inv_mast.item_id
		GROUP BY inv_m.item_id
	),0) AS total_qty_open_on_pos
	,purchaser.first_name AS buyer
	,p21_view_po_hdr.expected_date
	,p21_view_oe_hdr.requested_date AS required_date
	,carr.[name] AS carrier_name
	,p21_view_oe_hdr.order_date
	,p21_view_inv_loc.stockable
	,pw.first_name + ' ' + pw.last_name AS po_writer   -- SA 57563 PO Writer (buyer entered on the linked PO)
	
FROM p21_view_oe_line
LEFT JOIN p21_view_inv_mast
	ON p21_view_oe_line.inv_mast_uid = p21_view_inv_mast.inv_mast_uid
LEFT JOIN p21_view_inv_loc
	ON p21_view_oe_line.inv_mast_uid = p21_view_inv_loc.inv_mast_uid
	AND p21_view_oe_line.source_loc_id = p21_view_inv_loc.location_id
LEFT JOIN (
	SELECT inv_mast_uid, SUM(qty_on_hand) AS total_qty_on_hand
	FROM p21_view_inv_loc 
	GROUP BY inv_mast_uid
	) AS total_inv_loc
	ON total_inv_loc.inv_mast_uid = p21_view_oe_line.inv_mast_uid
LEFT JOIN p21_view_oe_hdr
	ON p21_view_oe_hdr.order_no = p21_view_oe_line.order_no
LEFT JOIN p21_view_customer	
	ON p21_view_customer.customer_id = p21_view_oe_hdr.customer_id
	AND p21_view_customer.company_id = p21_view_oe_hdr.company_id
--LEFT JOIN p21_view_oe_line_po
--	ON p21_view_oe_line_po.order_number = p21_view_oe_line.order_no
--	AND p21_view_oe_line_po.line_number = p21_view_oe_line.line_no
--	AND p21_view_oe_line_po.delete_flag = 'N'
--	-- Should I pull these two out?
--	AND p21_view_oe_line_po.cancel_flag = 'N'
--	AND p21_view_oe_line_po.completed = 'N'
-- SA 57563: same logic as kb_view_oe_line_po. connection_type 'V' links point at a vessel receipt, so follow it back to the real PO line.
LEFT JOIN p21_view_oe_line_po AS olp
	ON olp.order_number = p21_view_oe_line.order_no
	AND olp.line_number = p21_view_oe_line.line_no 
	AND olp.delete_flag = 'N'
	AND olp.cancel_flag = 'N'
LEFT JOIN p21_view_vessel_receipts_line AS vrl
	ON olp.connection_type = 'V'
	AND CONVERT(DECIMAL(19,0), vrl.vessel_receipts_hdr_uid) = olp.po_no
	AND CONVERT(DECIMAL(19,0), vrl.line_no) = olp.po_line_number
LEFT JOIN p21_view_po_line AS vpl
	ON vpl.po_line_uid = vrl.po_line_uid
	AND vpl.delete_flag <> 'Y'
	AND vpl.cancel_flag <> 'Y'
LEFT JOIN p21_view_supplier
	ON p21_view_oe_line.supplier_id = p21_view_supplier.supplier_id
LEFT JOIN p21_view_contacts AS purchaser
	ON p21_view_supplier.buyer_id = purchaser.id
LEFT JOIN p21_view_po_hdr 
	ON p21_view_po_hdr.po_no = CASE olp.connection_type WHEN 'V' THEN vpl.po_no ELSE olp.po_no END
LEFT JOIN p21_view_contacts AS pw                                 -- SA 57563 PO Writer
	ON pw.id = p21_view_po_hdr.requested_by
LEFT JOIN p21_view_address AS carr                                -- replaces kb_view_carrier (address where carrier_flag = 'Y')
	ON carr.id = p21_view_oe_hdr.carrier_id
	AND carr.carrier_flag = 'Y'
	
WHERE 
	-- Omit deleted, RMA, quotes, complete, not yet approved estore orders
	COALESCE(p21_view_oe_line.delete_flag,'N') = 'N'
	AND COALESCE(p21_view_oe_hdr.delete_flag,'N') = 'N'
	AND p21_view_oe_hdr.rma_flag = 'N' 
    AND p21_view_oe_hdr.projected_order = 'N'
	AND p21_view_oe_line.complete = 'N'
	AND p21_view_oe_hdr.approved = 'Y'	
	-- Include only backorders that are not samples/displays
	AND (p21_view_inv_mast.class_id2 IS NULL OR p21_view_inv_mast.class_id2 <> 'SAMPLES')
	AND p21_view_oe_line.disposition = 'B'
	-- Omit bill only carrier
	AND ISNULL(p21_view_oe_hdr.carrier_id,0) <> 3001102 

ORDER BY COALESCE(CAST(CASE olp.connection_type WHEN 'V' THEN vpl.po_no ELSE olp.po_no END AS VARCHAR), '') ASC
	,p21_view_oe_line.source_loc_id ASC
	,p21_view_inv_loc.product_group_id ASC
	,p21_view_inv_mast.class_id1 ASC