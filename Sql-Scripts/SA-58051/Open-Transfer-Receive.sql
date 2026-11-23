-- SA 58051 - Open Transfers needing RECEIVE (Excel / Power Query source)
-- Mirrors portal br_shp_open_xfer_rec_retrieval_v7 with no retrieval argument (returns everything).
-- Source changed from ds_view_transfers (retirement target, returns duplicate rows) to
-- v_transfer_portal_status. from_loc / to_loc are now numeric location IDs (Jere's request).
-- Dropped vs portal: rn.  Dates returned as real dates.
-- DEDUP CHANGED: portal keeps 1 row per transfer+ITEM, which hides real lines/shipments (48 lines / 19 transfers
-- on 2026-11-23). This keeps 1 row per transfer+shipment+LINE (removes only true duplicates).
-- Data warehouse: current through last night's ~2:05 AM restore of Prod.
WITH RankedTransfers AS (
    SELECT
        t.from_loc, t.to_loc, t.transfer_no, t.shipment_no, t.carrier, t.route_code,
        TRY_CONVERT(date, t.xfer_dt, 101)          AS xfer_dt,
        TRY_CONVERT(date, t.required_dt, 101)      AS required_dt,
        TRY_CONVERT(date, t.cur_promise_date, 101) AS cur_promise_date,
        t.day_of_week, t.line_no, t.item_id, t.item_desc,
        t.qty_shipped, t.qty_recvd, t.uom, t.status,
        CASE WHEN LEFT(t.created_by, 4) = 'AHI\' THEN SUBSTRING(t.created_by, 5, 40)
             ELSE t.created_by END                 AS created_by,
        t.order_no,
        ROW_NUMBER() OVER (PARTITION BY t.transfer_no, t.shipment_no, t.line_no
                           ORDER BY t.cur_promise_date DESC) AS rn
    FROM dbo.v_transfer_portal_status t
    WHERE t.Status_No NOT IN (1, 2, 5, 6) AND t.status <> 'PT Canceled'
)
SELECT
    RT.from_loc, RT.to_loc, RT.transfer_no, RT.shipment_no, RT.carrier, RT.route_code,
    RT.xfer_dt, RT.required_dt, RT.cur_promise_date, RT.day_of_week,
    RT.line_no, RT.item_id, RT.item_desc, RT.qty_shipped, RT.qty_recvd, RT.uom, RT.status,
    RT.created_by, RT.order_no, voh.packing_basis, vc.customer_name
FROM RankedTransfers RT
LEFT JOIN dbo.p21_view_oe_hdr  voh ON RT.order_no = voh.order_no
LEFT JOIN dbo.p21_view_customer vc ON voh.customer_id = vc.customer_id
WHERE RT.rn = 1
ORDER BY RT.required_dt, RT.from_loc, RT.transfer_no, RT.shipment_no, RT.line_no;
