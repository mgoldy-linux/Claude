-- SA 60861 VERSION 3 = v2 with the inv_loc join changed to oe_line.ship_loc_id (see "SA 60861 FIX"). Header 6305135.
--   Expect inv_loc_stockable = Y on all 5 lines (all stockable at 160). location_id column still reads 200 - unchanged on purpose.
-- SA 58047 VERSION 2 =OrderAck-Line-Datastream-Test.sql + inv_loc join / stockable column (see the two marked spots).
-- SA 58047 / SA 54321: current Order Ack LINE datastream, made runnable in SSMS.
-- The datastream text uses a PowerBuilder bind variable (:as_PrintOption) which SSMS cannot parse
-- (Msg 102 near ':'; the later 102/156 errors were just fallout from it). Replaced with a T-SQL
-- variable. Nothing else in the datastream was changed.
--   @as_PrintOption = '1'  -> remaining qty is folded into allocated, remaining shows 0
--   anything else          -> normal allocated / remaining split (use '0' for the default look)
-- header_number = the order's acknowledgement header (was 6100078 in the pasted datastream).

DECLARE @as_PrintOption varchar(1) = '0';
DECLARE @header_number  int        = 6305135; --6134368; --6100078;

SELECT p21_view_ord_ack_line.linexxxdef,
       p21_view_ord_ack_line.header_number,
       p21_view_ord_ack_line.order_no,
       p21_view_ord_ack_line.ordered_qty,
       CASE WHEN @as_PrintOption = '1' THEN p21_view_ord_ack_line.allocated_qty + p21_view_ord_ack_line.remaining_qty
            ELSE p21_view_ord_ack_line.allocated_qty
       END allocated_qty,
       CASE WHEN @as_PrintOption = '1' THEN 0
            ELSE p21_view_ord_ack_line.remaining_qty
       END remaining_qty,
       p21_view_ord_ack_line.ext_price,
       p21_view_ord_ack_line.qty_ordered,
       CASE WHEN @as_PrintOption = '1' THEN p21_view_ord_ack_line.qty_allocated + p21_view_ord_ack_line.remaining_qty
            ELSE p21_view_ord_ack_line.qty_allocated
       END qty_allocated,
       p21_view_ord_ack_line.qty_on_pick_tickets,
       p21_view_ord_ack_line.item_id,
       p21_view_ord_ack_line.extended_desc,
       p21_view_ord_ack_line.unit_of_measure,
       p21_view_ord_ack_line.unit_size,
       p21_view_ord_ack_line.qty_invoiced,
       CASE WHEN @as_PrintOption = '1' THEN
                 CASE WHEN p21_view_ord_ack_line.cust_part_no <> p21_view_ord_ack_line.item_id THEN
                           CASE WHEN inv_sub.inv_mast_uid IS NOT NULL THEN ordered_as_inv_mast.item_desc
                                ELSE p21_view_ord_ack_line.item_desc
                           END
                      ELSE p21_view_ord_ack_line.item_desc
                 END
            ELSE p21_view_ord_ack_line.item_desc
       END item_desc,
       p21_view_ord_ack_line.location_id,
       p21_view_ord_ack_line.line_number,
       p21_view_ord_ack_line.order_line_number,
       p21_view_ord_ack_line.disposition,
       p21_view_ord_ack_line.unit_price,
       p21_view_ord_ack_line.extended_price,
       p21_view_ord_ack_line.line_sales_tax,
       p21_view_ord_ack_line.customer_part_number,
       p21_view_ord_ack_line.customer_part_number ordered_as,
       p21_view_ord_ack_line.other_charge,
       p21_view_ord_ack_line.qty_canceled,
       p21_view_ord_ack_line.pricing_unit,
       p21_view_ord_ack_line.pricing_unit_size,
       p21_view_ord_ack_line.qty_staged,
       p21_view_ord_ack_line.assembly,
       p21_view_ord_ack_line.item_source,
       p21_view_ord_ack_line.rma_flag,
       p21_view_ord_ack_line.company_id,
       p21_view_ord_ack_line.required_date,
       p21_view_ord_ack_line.short_code,
       p21_view_ord_ack_line.customer_id,
       p21_view_ord_ack_line.oe_line_uid,
       p21_view_ord_ack_line.pricing_option,
       p21_view_ord_ack_line.parent_oe_line_uid,
       p21_view_ord_ack_line.detail_type,
       p21_view_ord_ack_line.lot_bill,
       p21_view_ord_ack_line.oe_line_scheduled,
       p21_view_ord_ack_line.freight_out,
       p21_view_ord_ack_line.freight_in,
       p21_view_ord_ack_line.pick_ticket_freight_out,
       p21_view_ord_ack_line.pick_ticket_freight_in,
       p21_view_ord_ack_line.currency_desc,
       p21_view_ord_ack_line.original_invoice_no,
       p21_view_ord_ack_line.original_invoice_date,
       p21_view_ord_ack_line.cust_po_no,
       p21_view_ord_ack_line.contract_bin_id,
       p21_view_ord_ack_line.bin_notes,
       p21_view_ord_ack_line.line,
       p21_view_ord_ack_line.line_feed,
       p21_view_ord_ack_line.line_station,
       p21_view_ord_ack_line.contract_part_no,
       p21_view_ord_ack_line.original_promise_date,
       p21_view_ord_ack_line.promise_date,
       oe_hdr.address_id,
       oe_line.inv_mast_uid,
       p21_view_ord_ack_line.item_bill_to_id,
       COALESCE(drv_PickTicketTax.total_tax, 0) total_tax,
       oe_line.complete,
       p21_view_ord_ack_line.cust_part_no,
       p21_view_ord_ack_line.line_seq_no,
       0 total_eco_fee,
       0 total_ecoo_fee_tax,
       p21_view_ord_ack_line.upc_code,
       p21_view_ord_ack_line.ean_code,
       p21_view_ord_ack_line.gtin_code,
       CASE WHEN iu_lf.unit_size IS NOT NULL AND inv_mast.rolled_item_flag = 'Y'
            THEN CAST(FLOOR(p21_view_ord_ack_line.qty_ordered/iu_lf.unit_size) AS varchar(255)) + '''' + ' '
                 + CAST(FLOOR(ROUND(p21_view_ord_ack_line.qty_ordered%iu_lf.unit_size/iu_lf.unit_size*12, 0)) AS varchar(255)) + ''''''
            ELSE '0''0'''''
       END qty_ordered_ft,
       inv_xref.their_item_id,
       inv_xref.extended_description,
       oe_line.return_cylinder_quantity,
       inv_loc.stockable AS inv_loc_stockable   -- SA 58047 NEW: stockable flag (Y/N) for the line's ship-from location; name = what Crystal sees (LINEXXXDEF.INV_LOC_STOCKABLE)
       /*Below column(s) added by CDS. DWOBJECT_UID = 6*/
       , p21_view_oe_line.extended_desc   -- same name as an earlier column; fine in SSMS, as in the datastream
       , p21_view_inv_mast.net_weight
FROM p21_view_ord_ack_line
INNER JOIN oe_hdr  ON (oe_hdr.order_no = p21_view_ord_ack_line.order_no)
INNER JOIN oe_line ON (oe_line.oe_line_uid = p21_view_ord_ack_line.oe_line_uid)
LEFT JOIN inv_mast AS ordered_as_inv_mast ON (ordered_as_inv_mast.item_id = p21_view_ord_ack_line.cust_part_no)
LEFT JOIN inv_sub ON (inv_sub.inv_mast_uid = ordered_as_inv_mast.inv_mast_uid)
                 AND (inv_sub.sub_inv_mast_uid = oe_line.inv_mast_uid)
                 AND (inv_sub.delete_flag = 'N')
LEFT JOIN (SELECT SUM(total_tax) total_tax, oe_pick_ticket.order_no
           FROM oe_pick_ticket (NOLOCK)
           WHERE NOT (oe_pick_ticket.delete_flag = 'Y' OR oe_pick_ticket.pick_and_hold = 'Y' OR oe_pick_ticket.auxiliary = 'Y')
           GROUP BY oe_pick_ticket.order_no) AS drv_PickTicketTax
       ON drv_PickTicketTax.order_no = oe_hdr.order_no AND oe_line.detail_type <> 3
LEFT JOIN inv_mast ON inv_mast.inv_mast_uid = oe_line.inv_mast_uid
-- SA 58047 NEW: item location row for the line's ship-from location (one row per item+location, so no row multiplication)
LEFT JOIN inv_loc ON inv_loc.inv_mast_uid = oe_line.inv_mast_uid
                 AND inv_loc.location_id  = oe_line.ship_loc_id   -- SA 60861 FIX: ship-from location of the line (was p21_view_ord_ack_line.location_id = sales/header location, e.g. 200, which wrongly flagged items Non-Stock when sourced from 160)
LEFT JOIN system_setting ss_lf ON ss_lf.name = 'linear_foot_uom'
LEFT JOIN item_uom iu_lf ON iu_lf.inv_mast_uid = oe_line.inv_mast_uid
                        AND iu_lf.unit_of_measure = ss_lf.value AND iu_lf.delete_flag = 'N'
LEFT JOIN inv_xref ON inv_xref.company_id = oe_hdr.company_id
                  AND inv_xref.customer_id = oe_hdr.customer_id
                  AND inv_xref.inv_mast_uid = oe_line.inv_mast_uid
                  AND inv_xref.their_item_id = oe_line.customer_part_number
/*Below joins added by CDS. DWOBJECT_UID = 6*/
LEFT JOIN p21_view_oe_line ON p21_view_oe_line.order_no = p21_view_ord_ack_line.order_no
                          AND p21_view_oe_line.oe_line_uid = p21_view_ord_ack_line.oe_line_uid
LEFT JOIN p21_view_inv_mast ON p21_view_inv_mast.item_id = p21_view_ord_ack_line.item_id
WHERE p21_view_ord_ack_line.header_number IN (@header_number);
