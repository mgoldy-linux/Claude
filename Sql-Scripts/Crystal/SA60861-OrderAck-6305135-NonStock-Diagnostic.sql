-- SA 60861: Order Ack 6305135 shows 4 Mapei lines as Non-Stock, but the items are stockable at location 160.
-- Order was placed out of location 200, material sourced from location 160 (per Chad Skelton).
-- Source: PDF C:\Users\mgoldyn\OneDrive - All Surfaces Inc\Documents\Crystal\Order-Ack\6305135-incorrect-order-ack-non-stock.pdf
--   Lines on the OA: MAP6BU503811 (Non-Stock), MAP6BU522911 (Non-Stock, B), MAP3BU001991 (Non-Stock),
--                    SCHKERDI200200 (no label), MAP4JA503833 (Non-Stock, B)
-- READ-ONLY. Run in SSMS. Works on Prod or the DW (asdwdb01.ahi.local / P21 - nightly restore, so the order
-- is there as of last night; inv_loc stock flags are as of last night too). Creates nothing.
-- Mirrors the SA 58047 datastream (OrderAck-Line-Datastream-Test-v2-inv_loc.sql): the Non-Stock label is
-- driven by inv_loc.stockable at the line's location_id (LINEXXXDEF.INV_LOC_STOCKABLE).

DECLARE @header_number int = 6305135;

------------------------------------------------------------------------------------------------
-- 1) What the OA datastream sees per line: location_id on the line + stockable at THAT location
--    Expect: location_id = 200 and inv_loc_stockable = N  ->  explains the Non-Stock label.
------------------------------------------------------------------------------------------------
SELECT v.line_number,
       v.item_id,
       v.item_desc,
       v.ordered_qty,
       v.allocated_qty,
       v.remaining_qty,
       v.disposition,
       v.location_id          AS ack_line_location_id,     -- location the datastream joins inv_loc on
       ol.ship_loc_id         AS oe_line_ship_loc_id,       -- ship-from on the order line
       v.item_source,
       il.stockable           AS inv_loc_stockable_at_line_loc,
       il.delete_flag         AS inv_loc_delete_flag
FROM p21_view_ord_ack_line v
INNER JOIN oe_line ol ON ol.oe_line_uid = v.oe_line_uid
LEFT JOIN inv_loc il  ON il.inv_mast_uid = ol.inv_mast_uid
                     AND il.location_id  = v.location_id
WHERE v.header_number = @header_number
ORDER BY v.line_number;

------------------------------------------------------------------------------------------------
-- 2) Same items side by side: stockable at 160 vs 200 (and qty on hand), plus where the line allocated from
------------------------------------------------------------------------------------------------
SELECT ol.line_no,
       im.item_id,
       ol.ship_loc_id                         AS oe_line_ship_loc_id,
       MAX(CASE WHEN il.location_id = 160 THEN il.stockable END)         AS stockable_160,
       MAX(CASE WHEN il.location_id = 200 THEN il.stockable END)         AS stockable_200,
       MAX(CASE WHEN il.location_id = 160 THEN il.qty_on_hand END)       AS qty_on_hand_160,
       MAX(CASE WHEN il.location_id = 200 THEN il.qty_on_hand END)       AS qty_on_hand_200,
       MAX(CASE WHEN il.location_id = 160 THEN il.delete_flag END)       AS delete_flag_160,
       MAX(CASE WHEN il.location_id = 200 THEN il.delete_flag END)       AS delete_flag_200
FROM oe_line ol
INNER JOIN inv_mast im ON im.inv_mast_uid = ol.inv_mast_uid
LEFT JOIN inv_loc il   ON il.inv_mast_uid = ol.inv_mast_uid
                      AND il.location_id IN (160, 200)
WHERE ol.order_no = CAST(@header_number AS varchar(20))   -- order_no and header_number are the same document number here
GROUP BY ol.line_no, im.item_id, ol.ship_loc_id
ORDER BY ol.line_no;

------------------------------------------------------------------------------------------------
-- 3) Header: sales location vs line locations (confirms "placed out of 200, sourced from 160")
------------------------------------------------------------------------------------------------
SELECT oh.order_no, oh.location_id AS oe_hdr_location_id, oh.order_date, oh.taker, oh.customer_id
FROM oe_hdr oh
WHERE oh.order_no = CAST(@header_number AS varchar(20));
