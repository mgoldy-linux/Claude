-----------------------
-- 20261026 SA 57563 add po_writer (PO Writer = po_hdr.requested_by, the Buyer entered on the PO) as the LAST column; this portal is limited to POs whose supplier buyer = you.
-- 20261026 SA 57563 replaced kb_view_edi_855_po_ack with asi_view_edi_855_po_ack, kb_view_users with p21_view_users, and kb_fn_packaging_convert (qty_ordered, qty_received) with direct p21_view_item_uom joins (fu/tu).
--          asi view takes the latest acknowledgement that has the line (kb view: latest header per PO) and returns one row per PO line - same view as purch_open_po_edi_ack_exceptions_v4.
-----------------------
SELECT 
	epa.supplier_name, 
	epa.po_no, 
	epa.hdr_date_created, 
	epa.line_no, 
	epa.item_id, 
	epa.extended_desc, 
	-- CONVERT TO QTY UNIT FROM PO LINE
	--qty_ordered, uom, qty_received, 
	CAST(epa.qty_ordered AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_ordered,
	pol.unit_of_measure AS uom,
	CASE WHEN epa.quantity_comparison = 'match' THEN '' ELSE '* Qty Changed *' END AS qty_check,
	CAST(epa.qty_received AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_received,	
	epa.po_ack_expected_ship_date, times_supplier_set_ship_date, 
	epa.date_due_last_modified AS expected_ship_date_last_modified,
	epa.ack_line_status, 
	epa.po_hdr_external_po_no, 
	epa.po_ack_external_po_no,
	epa.ack_line_received,
	epa.po_acks_received,
	pw.first_name + ' ' + pw.last_name AS po_writer   -- SA 57563 PO Writer (buyer entered on the PO)
	--,epa.po_line_unit_price,
	--epa.po_line_pricing_unit AS pricing_unit,
	-- has no unit
	--epa.ack_line_unit_price AS po_ack_unit_price 

FROM asi_view_edi_855_po_ack AS epa
INNER JOIN p21_view_users AS u ON epa.buyer_id = u.contact_id AND u.id = '<user_id>'
LEFT JOIN p21_view_po_line AS pol ON pol.po_no = epa.po_no AND pol.line_no = epa.line_no
-- SA 57563 PO Writer
LEFT JOIN p21_view_contacts AS pw ON pw.id = epa.requested_by
-- SA 57563 replaces kb_fn_packaging_convert: from unit = ack base uom, to unit = PO line unit of measure
LEFT JOIN p21_view_item_uom AS fu ON fu.inv_mast_uid = pol.inv_mast_uid AND fu.unit_of_measure = epa.uom AND fu.delete_flag = 'N'
LEFT JOIN p21_view_item_uom AS tu ON tu.inv_mast_uid = pol.inv_mast_uid AND tu.unit_of_measure = pol.unit_of_measure AND tu.delete_flag = 'N'

WHERE 
	-- Open purchase orders only
	epa.line_complete = 'N' AND epa.hdr_complete = 'N'
	-- Limit to supplier
	AND (:supplier_id IS NULL OR supplier_id = :supplier_id)
	-- Limit to Line Status
	AND (:line_status IS NULL OR SUBSTRING(ack_line_status,1,2) = :line_status)
	-- Limit to number of Acknowledgements Received
	AND (:ack_received_count IS NULL OR po_acks_received = :ack_received_count)

ORDER BY 
	-- Sort by most recently received po acknowledgements
	--ack_line_received DESC 
	epa.po_no, epa.line_no
