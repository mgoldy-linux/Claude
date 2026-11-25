-- v4 2026-11-24 - UOM-conversion rounding residue, 4th occurrence (Angela Porth, transfer 8413055, shipment 382898)
--  v3 (11/13) made status 7 ("shipped, not received") tolerant, but only when the header shipped_flag = 'y'. P21 leaves the header
--  shipped_flag = 'n' when the shipment is a hair short (1.999999992 of 2), so the row hit the status-3 branch first and showed
--  "Shipped Partial" on the Ship half of Open Transfers.
--  (c) NEW first branch ahead of status 3: printed 'y', header shipped_flag 'n', shipment row_status_flag 974, nothing received,
--      shipped > 0, within 0.0001 of but NOT exactly equal to qty_to_transfer -> status 7 (both CASE copies; exact-equal rows are untouched, as in v3). Status 7 is hidden by Ship V10 (hides 7-12)
--      and still listed by Rec V9P (hides 1,2,5,6), so the destination can still receive it.
--  Everything else is unchanged from v3 (status-7 tolerance for shipped_flag 'y', received-residue filter, WHERE clause).
--  Deploy: Play first, then Prod after VERIFY-v_transfer_portal_status-v4-readonly.sql. Rollback = rerun the v3 script (same folder).
--  The USE line below is deliberately NOT Prod - change it on purpose.

USE [P21Play] --[P21Dev]  --[P21BusinessRules] --[P21Training] --[P21]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER VIEW [dbo].[v_transfer_portal_status]
AS
WITH ShippedQuantities AS (
    -- Summarize shipped quantities by transfer line
    SELECT 
        sh.transfer_no,
        sl.transfer_line_no,
        m.item_id,
        SUM(sl.sku_qty_shipped) AS qty_shipped,
        SUM(sl.sku_qty_shipped * m.weight) AS items_shipped_wt -- mg 2025-04-02: added weight calculation
    FROM p21_view_transfer_shipment_hdr sh
    INNER JOIN p21_view_transfer_shipment_line sl 
        ON sh.transfer_shipment_hdr_uid = sl.transfer_shipment_hdr_uid
    INNER JOIN p21_view_inv_mast m 
        ON sl.inv_mast_uid = m.inv_mast_uid
    GROUP BY 
        sh.transfer_no,
        sl.transfer_line_no,
        m.item_id
),
ReceivedQuantities AS (
    -- Summarize received quantities by transfer shipment
    SELECT 
        h.po_number AS shipment_no,
        l.po_line_number,
        l.item_id,
        SUM(l.qty_received) AS qty_received
    FROM p21_view_inventory_receipts_hdr h
    INNER JOIN p21_view_inventory_receipts_line l    
        ON h.receipt_number = l.receipt_number
    WHERE h.receipt_type = 't' 
    GROUP BY 
        h.po_number,
        l.po_line_number,
        l.item_id
)
SELECT 
    -- Location Information
    tr.from_location_id[from_loc],
	TRIM(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(tr.from_location_name,'All Surfaces',''),'All Tile / CCS',''),'Blakely',''),'Cartwright',''),'Walcro',''))[from_name],
    tr.to_location_id[to_loc],
    TRIM(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(tr.to_location_name,'All Surfaces',''),'All Tile / CCS',''),'Blakely',''),'Cartwright',''),'Walcro',''))[to_name],
    
    -- Transfer Identifiers
    tr.transfer_no,
    tr.line_no,
    oh.order_no,
    ISNULL(CAST(sl.transfer_shipment_hdr_uid AS VARCHAR(8)), '') AS shipment_no,
    
    -- Shipping Information
    ISNULL(a.name, '**FIX CARRIER**') AS carrier,
    sr.route_code,
    
    -- Dates (using CONVERT for performance - 101 = MM/DD/YYYY format)
    CONVERT(VARCHAR(10), tr.transfer_date, 101) AS xfer_dt,
    CONVERT(VARCHAR(10), olpd.promise_date, 101) AS cur_promise_date,
    DATENAME(dw, olpd.promise_date) AS day_of_week,
    ISNULL(CONVERT(VARCHAR(10), th.printed_date, 101), '') AS print_dt,
    CONVERT(VARCHAR(10), ol.required_date, 101) AS required_dt,
    CONVERT(VARCHAR(10), tr.planned_recpt_date, 101) AS plan_recpt_dt,
    CONVERT(VARCHAR(10), oh.promise_date, 101) AS hdr_promise_dt, -- mg 2025-08-12
    CONVERT(VARCHAR(10), th.required_date, 101) AS hdr_required_dt, -- mg 2025-08-12
    
    -- Status Flags
    th.printed,
    th.shipped_flag,
    tl.row_status,
    ISNULL(CAST(sl.row_status_flag AS VARCHAR(8)), '') AS ship_row_status,
    
    -- Item Information
    tr.item_id,
    tr.item_desc,
    m.base_unit AS uom,
    
    -- Quantities
    tl.qty_to_transfer,
    (tl.qty_to_transfer * m.weight) AS items_xfer_wt, -- mg 2025-04-02: added weight
    ISNULL(sl.sku_qty_shipped, 0) AS qty_shipped,
    ISNULL(rl.qty_received, 0) AS qty_recvd,
    
    -- Calculated Quantities (using CASE for clarity)
    CASE    
        WHEN tl.qty_to_transfer < ISNULL(sl.sku_qty_shipped, 0) THEN 0
        ELSE tl.qty_to_transfer - ISNULL(sl.sku_qty_shipped, 0)
    END AS qty_not_shipped,
    
    CASE
        WHEN ISNULL(sl.sku_qty_shipped, 0) < ISNULL(rl.qty_received, 0) THEN 0 
        ELSE ISNULL(sl.sku_qty_shipped, 0) - ISNULL(rl.qty_received, 0)
    END AS qty_not_received,
    
    -- Status Determination
    CASE
        WHEN th.printed = 'n' THEN 1
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND tr.qty_transferred = 0 THEN 2
        -- v4 2026-11-24: shipped-but-unreceived rounding residue with header shipped_flag still 'n' (8413055) -> status 7, not 3
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NULL
             AND ISNULL(sl.sku_qty_shipped, 0) > 0 AND ISNULL(sl.sku_qty_shipped, 0) <> tl.qty_to_transfer   -- residue only: exact-equal rows untouched (25 Nov verify: 61 exact rows on 3 transfers 125->121 would have changed)
             AND ABS(tl.qty_to_transfer - ISNULL(sl.sku_qty_shipped, 0)) < 0.0001 THEN 7
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NULL THEN 3 -- 974 = Partial Ship status
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NOT NULL THEN 4
        -- SA 55232 2026-09-22: UOM-conversion rounding residue keeps native shipped_flag at 'N' forever;
        -- catch it here (before the exact-equality status-5 branches) so it isn't mislabeled "Shipped Partial"
        WHEN th.printed = 'y' AND sl.row_status_flag = 701 AND rl.qty_received IS NOT NULL
             AND ABS(ISNULL(sl.sku_qty_shipped, 0) - tl.qty_to_transfer) < 0.0001
             AND ABS(ISNULL(sl.sku_qty_shipped, 0) - ISNULL(rl.qty_received, 0)) < 0.0001
            THEN 9
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 701 AND sl.sku_qty_shipped = rl.qty_received AND rl.qty_received <> 0 THEN 5 -- 701 = Complete status
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND sl.row_status_flag = 701 AND ISNULL(sl.sku_qty_shipped, 0) < tl.qty_to_transfer AND sl.sku_qty_shipped = rl.qty_received AND rl.qty_received <> 0 THEN 5 -- mg 2024-03-28
        WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 701 AND sl.sku_qty_shipped < rl.qty_received AND rl.qty_received <> 0 THEN 6
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND ABS(tr.qty_to_transfer - ISNULL(sl.sku_qty_shipped, 0)) < 0.0001 AND rl.qty_received IS NULL THEN 7
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer = tr.qty_transferred AND tr.qty_to_transfer <> sl.sku_qty_shipped AND rl.qty_received IS NULL THEN 8
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer = tr.qty_transferred AND rl.qty_received IS NOT NULL THEN 9
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer < tr.qty_transferred AND rl.qty_received IS NULL THEN 10
        WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer < tr.qty_transferred AND rl.qty_received IS NOT NULL THEN 11
        WHEN tl.row_status = 2 AND ISNULL(CAST(sl.row_status_flag AS VARCHAR(8)), '') = '' THEN 12
        ELSE 13
    END AS Status_No,
    
    -- Status Name (from lookup table)
    ISNULL(tsl.status_name, 'Research') AS Status,
    
    -- Additional Fields
    th.created_by,
    sh.transfer_shipment_no

FROM p21_view_open_transfers_report tr

-- Core transfer information
INNER JOIN p21_view_transfer_hdr th
    ON tr.transfer_no = th.transfer_no

INNER JOIN p21_view_transfer_line tl
    ON tr.transfer_no = tl.transfer_no
    AND tr.line_no = tl.line_no

-- Shipment information
LEFT JOIN p21_view_transfer_shipment_hdr sh
    ON tr.transfer_no = sh.transfer_no

LEFT JOIN p21_view_transfer_shipment_line sl
    ON sh.transfer_shipment_hdr_uid = sl.transfer_shipment_hdr_uid
    AND tr.line_no = sl.transfer_line_no

-- Use CTE for shipped quantities (already summarized)
LEFT JOIN ShippedQuantities sc
    ON tr.transfer_no = sc.transfer_no
    AND tr.line_no = sc.transfer_line_no

-- Carrier information
LEFT JOIN p21_view_address a
    ON th.carrier_id = a.id

-- Item master for UOM and weight
LEFT JOIN p21_view_inv_mast m 
    ON tl.inv_mast_uid = m.inv_mast_uid

-- Use CTE for received quantities (already summarized)
LEFT JOIN ReceivedQuantities rl
    ON sh.transfer_shipment_hdr_uid = rl.shipment_no
    AND sl.transfer_line_no = rl.po_line_number

-- Order linkage (mg 2025-07-02)
LEFT JOIN p21_view_oe_line_po olp
    ON tl.transfer_no = olp.po_no 
    AND tl.line_no = olp.po_line_number 
    AND olp.delete_flag = 'N'

LEFT JOIN p21_view_oe_hdr oh
    ON oh.order_no = olp.order_number

-- Order line details (mg 2025-08-12)
-- FIXED: Added correlation to olp.line_number to prevent cartesian product
LEFT JOIN p21_view_oe_line ol
    ON oh.order_no = ol.order_no 
    AND oh.oe_hdr_uid = ol.oe_hdr_uid
    AND olp.line_number = ol.line_no -- CRITICAL: Links to specific order line
    AND ol.delete_flag = 'N'

LEFT JOIN p21_view_oe_line_promise_date olpd
    ON ol.oe_line_uid = olpd.oe_line_uid

-- Shipping route (mg 2026-02-20: fall back to order header route when transfer header route is null)
LEFT JOIN p21_view_shipping_route sr
    ON COALESCE(th.shipping_route_uid, oh.shipping_route_uid) = sr.shipping_route_uid

-- Status lookup table
LEFT JOIN transfer_status_lookup tsl
    ON tsl.status_no = (
        CASE
            WHEN th.printed = 'n' THEN 1
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND tr.qty_transferred = 0 THEN 2
            -- v4 2026-11-24: shipped-but-unreceived rounding residue with header shipped_flag still 'n' (8413055) -> status 7, not 3
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NULL
                 AND ISNULL(sl.sku_qty_shipped, 0) > 0 AND ISNULL(sl.sku_qty_shipped, 0) <> tl.qty_to_transfer   -- residue only: exact-equal rows untouched (25 Nov verify: 61 exact rows on 3 transfers 125->121 would have changed)
                 AND ABS(tl.qty_to_transfer - ISNULL(sl.sku_qty_shipped, 0)) < 0.0001 THEN 7
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NULL THEN 3
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 974 AND rl.qty_received IS NOT NULL THEN 4
            -- SA 55232 2026-09-22: kept in sync with the Status_No CASE above
            WHEN th.printed = 'y' AND sl.row_status_flag = 701 AND rl.qty_received IS NOT NULL
                 AND ABS(ISNULL(sl.sku_qty_shipped, 0) - tl.qty_to_transfer) < 0.0001
                 AND ABS(ISNULL(sl.sku_qty_shipped, 0) - ISNULL(rl.qty_received, 0)) < 0.0001
                THEN 9
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 701 AND sl.sku_qty_shipped = rl.qty_received AND rl.qty_received <> 0 THEN 5
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND sl.row_status_flag = 701 AND ISNULL(sl.sku_qty_shipped, 0) < tl.qty_to_transfer AND sl.sku_qty_shipped = rl.qty_received AND rl.qty_received <> 0 THEN 5
            WHEN th.printed = 'y' AND th.shipped_flag = 'n' AND sl.row_status_flag = 701 AND sl.sku_qty_shipped < rl.qty_received AND rl.qty_received <> 0 THEN 6
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND ABS(tr.qty_to_transfer - ISNULL(sl.sku_qty_shipped, 0)) < 0.0001 AND rl.qty_received IS NULL THEN 7
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer = tr.qty_transferred AND tr.qty_to_transfer <> sl.sku_qty_shipped AND rl.qty_received IS NULL THEN 8
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer = tr.qty_transferred AND rl.qty_received IS NOT NULL THEN 9
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer < tr.qty_transferred AND rl.qty_received IS NULL THEN 10
            WHEN th.printed = 'y' AND th.shipped_flag = 'y' AND tr.qty_to_transfer < tr.qty_transferred AND rl.qty_received IS NOT NULL THEN 11
            WHEN tl.row_status = 2 AND ISNULL(CAST(sl.row_status_flag AS VARCHAR(8)), '') = '' THEN 12
            ELSE 13
        END
    )
-- 2026-11-13: drop lines that are functionally complete but carry a UOM-conversion rounding residue (P21 never
-- closes them: header shipped_flag/complete_flag and line row_status stay open). Shipped and received are both within
-- 0.0001 of qty_to_transfer, shipment is complete (701), and the quantities are not exactly equal. Exact-equal rows are
-- NOT touched by this predicate. CASE keeps NULLs deterministic (a bare NOT(...) would drop rows on UNKNOWN).
WHERE (CASE WHEN th.printed = 'y' AND sl.row_status_flag = 701 AND rl.qty_received IS NOT NULL
             AND ABS(ISNULL(sl.sku_qty_shipped, 0) - tl.qty_to_transfer) < 0.0001
             AND ABS(ISNULL(sl.sku_qty_shipped, 0) - ISNULL(rl.qty_received, 0)) < 0.0001
             AND (ISNULL(sl.sku_qty_shipped, 0) <> tl.qty_to_transfer OR ISNULL(sl.sku_qty_shipped, 0) <> ISNULL(rl.qty_received, 0))
            THEN 1 ELSE 0 END) = 0;
GO
