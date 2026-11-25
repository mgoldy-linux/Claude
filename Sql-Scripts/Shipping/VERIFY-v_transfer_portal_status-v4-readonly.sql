-- READ-ONLY verification for v_transfer_portal_status v4 (shipped-unreceived residue with header shipped_flag 'n'). Run on PROD in SSMS.
-- Creates only #temp tables. Baseline (#v_old) = the LIVE view, which must still be v3; v4 logic is built into #v_new below.
-- Run it BEFORE deploying v4 - after the CREATE, live == v4 and sections 2-4 are meaningless (the check in 0 will say so).
-- Expected: section 2 = only status 3 -> 7 rows (8413055 and any other residue), 0 added/removed rows; section 3 shows the Ship half
-- hides them and the Rec half still lists them. Anything else = surprise: stop and look before deploying.
SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#v_old') IS NOT NULL DROP TABLE #v_old;
IF OBJECT_ID('tempdb..#v_new') IS NOT NULL DROP TABLE #v_new;

PRINT '0) is the live view v3 and not yet v4? (expect v3_marker = 1, v4_marker = 0)';
SELECT CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.v_transfer_portal_status')) LIKE '%2026-11-13%' THEN 1 ELSE 0 END AS v3_marker,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.v_transfer_portal_status')) LIKE '%v4 2026-11-24%' THEN 1 ELSE 0 END AS v4_marker;

SELECT * INTO #v_old FROM dbo.v_transfer_portal_status;   -- live = v3

-- v4 logic (= the CREATE script)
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

INTO #v_new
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

PRINT '1) row counts (expect equal: v4 changes a status, never adds or removes rows)';
SELECT (SELECT COUNT(*) FROM #v_old) AS rows_live_v3, (SELECT COUNT(*) FROM #v_new) AS rows_v4;

PRINT '2) rows v4 returns differently from live (expect only Status_No 3 -> 7; set-based EXCEPT, so duplicate view rows cannot fake a change)';
SELECT o.transfer_no, o.line_no, o.from_loc, o.to_loc, o.shipment_no, o.Status_No AS old_status_no, o.Status AS old_status,
       n.Status_No AS new_status_no, n.Status AS new_status, o.qty_to_transfer, o.qty_shipped, o.qty_recvd, o.shipped_flag
FROM (SELECT * FROM #v_old EXCEPT SELECT * FROM #v_new) o
LEFT JOIN #v_new n ON n.transfer_no = o.transfer_no AND n.line_no = o.line_no AND ISNULL(n.shipment_no,'') = ISNULL(o.shipment_no,'')
ORDER BY o.transfer_no;

PRINT '2b) changes grouped by old -> new status (expect one group: 3 -> 7)';
SELECT o.Status_No AS old_status_no, n.Status_No AS new_status_no, COUNT(*) AS n_rows
FROM (SELECT * FROM #v_old EXCEPT SELECT * FROM #v_new) o
LEFT JOIN #v_new n ON n.transfer_no = o.transfer_no AND n.line_no = o.line_no AND ISNULL(n.shipment_no,'') = ISNULL(o.shipment_no,'')
GROUP BY o.Status_No, n.Status_No;

PRINT '3) portal visibility of the changed rows: Ship V10 hides 7-12, Rec V9P hides 1,2,5,6 (expect ship_before=1, ship_after=0, rec_before=1, rec_after=1)';
SELECT SUM(CASE WHEN o.Status_No NOT IN (7,8,9,10,11,12) THEN 1 ELSE 0 END) AS ship_before,
       SUM(CASE WHEN n.Status_No NOT IN (7,8,9,10,11,12) THEN 1 ELSE 0 END) AS ship_after,
       SUM(CASE WHEN o.Status_No NOT IN (1,2,5,6) THEN 1 ELSE 0 END) AS rec_before,
       SUM(CASE WHEN n.Status_No NOT IN (1,2,5,6) THEN 1 ELSE 0 END) AS rec_after
FROM (SELECT * FROM #v_old EXCEPT SELECT * FROM #v_new) o
LEFT JOIN #v_new n ON n.transfer_no = o.transfer_no AND n.line_no = o.line_no AND ISNULL(n.shipment_no,'') = ISNULL(o.shipment_no,'');

PRINT '4) lines that are NOT changed but look like residue (974, header N, within 0.0001 of qty, ALREADY received -> status 4): review only';
SELECT transfer_no, line_no, from_loc, to_loc, shipment_no, Status_No, Status, qty_to_transfer, qty_shipped, qty_recvd
FROM #v_new
WHERE shipped_flag = 'n' AND ship_row_status = '974' AND qty_recvd > 0 AND ABS(qty_to_transfer - qty_shipped) < 0.0001 AND Status_No = 4;

PRINT '5) transfer 8413055 now (expect Status_No 7 in v4)';
SELECT transfer_no, line_no, shipment_no, Status_No, Status, qty_to_transfer, qty_shipped, qty_recvd FROM #v_new WHERE transfer_no = 8413055;

DROP TABLE #v_old, #v_new;
