-- SA 58051 - Open Transfers needing SHIP (Excel / Power Query source)
-- Mirrors portal br_shp_open_xfer_ship_retrieval_v10a with no retrieval arguments (returns everything).
-- Source: v_transfer_portal_status (no ds_/kb_/js_ objects).
-- Dropped vs portal (per Jere's sheet): from_name, to_name, customer_name, rn.
-- DEDUP CHANGED: portal keeps 1 row per transfer+ITEM, which hides real lines when an item is on 2+ lines of
-- one transfer (24 lines / 15 transfers on 2026-11-23). This keeps 1 row per transfer+LINE (removes only true duplicates).
-- Dates returned as real dates (portal returns text) so Excel can sort / filter / chart them.
-- Data warehouse: current through last night's ~2:05 AM restore of Prod.
WITH RankedTransfers AS (
    SELECT
        t.from_loc, t.to_loc, t.transfer_no, t.carrier, t.route_code,
        TRY_CONVERT(date, t.xfer_dt, 101)          AS xfer_dt,
        TRY_CONVERT(date, t.required_dt, 101)      AS required_dt,
        TRY_CONVERT(date, t.cur_promise_date, 101) AS cur_promise_date,
        t.day_of_week, t.line_no, t.item_id, t.item_desc,
        t.qty_to_transfer, t.items_xfer_wt, t.qty_shipped, t.qty_not_shipped,
        t.uom, t.status,
        CASE WHEN LEFT(t.created_by, 4) = 'AHI\' THEN SUBSTRING(t.created_by, 5, 40)
             ELSE t.created_by END                 AS created_by,
        t.order_no,
        ROW_NUMBER() OVER (PARTITION BY t.transfer_no, t.line_no
                           ORDER BY t.cur_promise_date DESC) AS rn
    FROM dbo.v_transfer_portal_status t
    WHERE t.Status_No NOT IN (7, 8, 9, 10, 11, 12)
)
SELECT
    RT.from_loc, RT.to_loc, RT.transfer_no, RT.carrier, RT.route_code,
    RT.xfer_dt, RT.required_dt, RT.cur_promise_date, RT.day_of_week,
    RT.line_no, RT.item_id, RT.item_desc,
    RT.qty_to_transfer, RT.items_xfer_wt, RT.qty_shipped, RT.qty_not_shipped,
    RT.uom, RT.status, RT.created_by, RT.order_no, voh.packing_basis
FROM RankedTransfers RT
LEFT JOIN dbo.p21_view_oe_hdr voh ON RT.order_no = voh.order_no
WHERE RT.rn = 1
ORDER BY RT.required_dt, RT.to_loc, RT.transfer_no, RT.line_no;
