----------------------- 
-- Created by Karen Benish
-- October 10, 2019
-- Compares the purchase order acknowledgements we get from suppliers to what we sent them
-- IF USING IN A TEST DB DO NOT FORGET TO RUN SISM TO BRING THEM IN
-- SA 29393 add price changes & add buyer ID  - ensre no ack price change is blank
-- SA 41544 add another change column for the PO ACK Expected Ship Date 
-- 20261026 SA 57563 add supplier_buyer (Buyer from Supplier Maintenance, Purchase tab) as the LAST column; buyer_id above is already the PO writer (po_hdr.requested_by)
-- 20261026 SA 57563 replaced kb_fn_packaging_convert (qty_ordered, qty_received) with direct p21_view_item_uom joins (fu/tu) - no custom function.
----------------------- 
WITH OpenPoAcknowledgements AS (
    SELECT
        epa.supplier_name,epa.requested_by[buyer_id],
        epa.po_no,
        epa.hdr_date_created,
        epa.line_no,
        epa.item_id,
        epa.extended_desc,
        -- CONVERT TO QTY UNIT FROM PO LINE
        CAST(epa.qty_ordered AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_ordered,
        pol.unit_of_measure AS uom,
        CASE WHEN epa.quantity_comparison = 'match' THEN '' ELSE '* Qty Changed *' END AS qty_check,
        CAST(epa.qty_received AS FLOAT) * CAST(fu.unit_size AS FLOAT) / CAST(tu.unit_size AS FLOAT) AS qty_received,
        
        -- ** New Price Columns Added Here **
        epa.po_line_unit_price AS unit_price_ordered,
		epa.ack_line_unit_price AS unit_price_acknowledged,
        -- New column to indicate price discrepancy
        /*CASE
            WHEN epa.po_line_unit_price != epa.ack_line_unit_price THEN 'PRICE CHANGED'
            ELSE ''
        END AS price_mismatch,*/
	 CASE WHEN epa.ack_line_status IS NULL THEN '' WHEN epa.unit_price_comparison = 'match' THEN '' ELSE '* Price Changed *' END as price_mismatch,	
        -- ** End of New Price Columns **
        
        epa.po_ack_expected_ship_date,
        CASE WHEN epa.po_ack_expected_ship_date IS NULL THEN '' WHEN epa.ack_line_status IS NULL THEN '' WHEN epa.ship_date_comparison = 'match' THEN '' ELSE '* Date Changed *' END AS ship_date_check,
        epa.times_supplier_set_ship_date,
        epa.date_due_last_modified AS expected_ship_date_last_modified,
        epa.ack_line_status,
        epa.po_hdr_external_po_no,
        epa.po_ack_external_po_no,
        epa.ack_line_received,
        epa.po_acks_received,
        COALESCE(sb.first_name + ' ' + sb.last_name, 'NOT SET FOR SUPPLIER ' + epa.supplier_name) AS supplier_buyer   -- SA 57563
    FROM
        asi_view_edi_855_po_ack AS epa
    LEFT JOIN
        p21_view_po_line AS pol ON pol.po_no = epa.po_no AND pol.line_no = epa.line_no
    -- SA 57563 supplier buyer (Supplier Maintenance, Purchase tab)
    LEFT JOIN p21_view_contacts AS sb ON sb.id = epa.buyer_id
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
		-- Limit to requested_by
		AND (:requested_by IS NULL OR requested_by = :requested_by)
)
-- Final SELECT statement that retrieves data from the CTE
SELECT
    supplier_name,buyer_id,
    po_no,
    hdr_date_created,
    line_no,
    item_id,
    extended_desc,
    qty_ordered,
    uom,
    qty_check,
    qty_received,
    -- Select the new price columns
    unit_price_ordered,
	price_mismatch,
    unit_price_acknowledged,
    po_ack_expected_ship_date,
    ship_date_check,
    times_supplier_set_ship_date,
    expected_ship_date_last_modified,
    ack_line_status,
    po_hdr_external_po_no,
    po_ack_external_po_no,
    ack_line_received,
    po_acks_received,
    supplier_buyer
FROM
    OpenPoAcknowledgements
ORDER BY
    po_no,
    line_no;
