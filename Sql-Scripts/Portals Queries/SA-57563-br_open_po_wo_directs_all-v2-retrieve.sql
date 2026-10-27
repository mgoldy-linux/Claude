----------------------- 
-- Created by Karen Benish
-- October 14, 2016
-- Based on the open_po_with_line_detail portal from Allen
-- 08/09/2022: Added product group
-- 20261026 SA 57563 add po_writer (PO Writer = p21_view_po_hdr.requested_by, the Buyer entered on the PO) as the LAST column,
--          next to buyer (Buyer from Supplier Maintenance, Purchase tab). New column goes last so existing column positions do not shift.
-- 20261026 SA 57563 replaced kb_view_item_classifications_loc100 with direct inv_mast / class / product_group joins (im, c1, pg).
-- 20261026 SA 57563 replaced kb_fn_packaging_convert (qty_ordered, qty_received) with direct p21_view_item_uom joins (fu/tu) - no custom function.
----------------------- 

SELECT 
	p21_view_po_hdr.po_no, 
	pg.product_group_desc AS product_group,
	c1.class_description AS mfg,
	im.item_id,
	im.extended_desc,
	CAST(p21_view_po_line.qty_ordered AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_ordered,
	CAST(p21_view_po_line.qty_received AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_received,
	im.default_selling_unit AS qty_unit,	
	p21_view_po_line.line_no,
	p21_view_po_hdr.location_id,   
	CASE p21_view_po_hdr.po_type
		WHEN 'R' THEN 'Requisition PO'
		WHEN 'S' THEN 'Regular (stock requirements or manual)'
		WHEN 'B' THEN 'Regular (for backorders)'
		--WHEN 'D' THEN 'Direct Ship' omitted in where clause
		WHEN 'P' THEN 'Special'
		--WHEN 'Q' THEN 'Vendor RFQ' omitted in where clause
		WHEN 'N' THEN 'Non-Stock'
		WHEN 'X' THEN 'Secondary Process PO'
		WHEN 'E' THEN 'Service Order PO'
		ELSE p21_view_po_hdr.po_type
	END AS po_type,   
	COALESCE(purchaser.first_name + ' ' + purchaser.last_name, 'NOT SET FOR SUPPLIER ' + p21_view_supplier.supplier_name ) AS buyer,
	p21_view_po_hdr.order_date,   
	p21_view_po_line.date_due AS line_expected_date,
--	p21_view_po_line.received_date,
	p21_view_po_line.supplier_ship_date,    
--	p21_view_po_line.required_date,
	po_line_ud.status AS backordered,
	p21_view_po_hdr.external_po_no,
	p21_view_po_line.expedite_notes,
	pw.first_name + ' ' + pw.last_name AS po_writer   -- SA 57563 PO Writer (buyer entered on the PO)

FROM p21_view_po_line
LEFT JOIN p21_view_po_hdr 
	ON p21_view_po_line.po_no = p21_view_po_hdr.po_no  
LEFT JOIN p21_view_supplier
	ON p21_view_po_hdr.supplier_id = p21_view_supplier.supplier_id
LEFT JOIN p21_view_contacts AS purchaser
	ON purchaser.id = p21_view_supplier.buyer_id
LEFT JOIN p21_view_contacts AS pw   -- SA 57563 PO Writer
	ON pw.id = p21_view_po_hdr.requested_by
LEFT JOIN po_line_ud WITH(NOLOCK)
	ON po_line_ud.po_no = p21_view_po_line.po_no
	AND po_line_ud.line_no = p21_view_po_line.line_no
-- SA 57563 replaces kb_view_item_classifications_loc100 (ic): join inv_mast / class / product_group directly.
LEFT JOIN inv_mast AS im
	ON im.inv_mast_uid = p21_view_po_line.inv_mast_uid
LEFT JOIN class AS c1
	ON c1.class_id = im.class_id1
	AND c1.class_number = 1
	AND c1.class_type = 'IV'
LEFT JOIN product_group AS pg
	ON pg.product_group_id = im.default_product_group
-- SA 57563 replaces kb_fn_packaging_convert: from unit = PO line pricing unit, to unit = default selling unit.
LEFT JOIN p21_view_item_uom AS fu
	ON fu.inv_mast_uid = p21_view_po_line.inv_mast_uid
	AND fu.unit_of_measure = p21_view_po_line.pricing_unit
	AND fu.delete_flag = 'N'
LEFT JOIN p21_view_item_uom AS tu
	ON tu.inv_mast_uid = p21_view_po_line.inv_mast_uid
	AND tu.unit_of_measure = im.default_selling_unit
	AND tu.delete_flag = 'N'

WHERE 
	p21_view_po_hdr.complete = 'N' 
	AND p21_view_po_line.complete = 'N'
	AND p21_view_po_hdr.delete_flag = 'N'
	AND p21_view_po_line.delete_flag = 'N' 
	AND ISNULL(p21_view_po_hdr.po_type,'') <> 'Q' 
	AND ISNULL(p21_view_po_hdr.po_type,'') <> 'D' 
	-- Samples Only 
	--AND im.default_product_group = 'SAMPLES'
	-- Nonsamples Only
	AND ISNULL(im.default_product_group,'') <> 'SAMPLES'

ORDER BY COALESCE(purchaser.first_name, 'NOT SET FOR SUPPLIER ' + p21_view_supplier.supplier_name ) ASC,
	  c1.class_description ASC,
	  p21_view_po_line.date_due ASC
