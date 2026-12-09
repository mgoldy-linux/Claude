/* Lot-header rebuild - BEFORE snapshot (SA 61141, same class as SA 58275). READ-ONLY on P21 data.
   Run on PROD in SSMS BEFORE Rebuild Inventory Quantities (extended + allow inventory value) for ONE item + location.
   Set @item and @loc below. Repeat for each item; snapshots accumulate in the same window, one set per item.

   The snapshot lives in a GLOBAL TEMP table (##RebuildSnap): it survives only while this SSMS window/connection
   stays open. Run script 2 (AFTER) from the SAME window. The snapshot is also printed - paste it into the ticket /
   Work-Log so the record outlives the session. Nothing permanent is created in the P21 database.

   Safety: if a BEFORE already exists for this item, the script STOPS (re-running after the rebuild would overwrite
   the only record). Set @overwrite = 1 only if you know no rebuild has happened yet. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @item      varchar(40)   = 'CBT900876E',   -- <<< item to rebuild
        @loc       decimal(19,0) = 342,            -- <<< location
        @overwrite bit           = 0;

DECLARE @uid int = (SELECT inv_mast_uid FROM dbo.inv_mast WHERE item_id = @item);
IF @uid IS NULL BEGIN RAISERROR('Item %s not found in inv_mast.', 16, 1, @item); RETURN; END;

IF OBJECT_ID('tempdb..##RebuildSnap') IS NULL
    CREATE TABLE ##RebuildSnap (
        item_id       varchar(40)   NOT NULL,
        location_id   decimal(19,0) NOT NULL,
        phase         varchar(6)    NOT NULL,   -- BEFORE / AFTER
        taken_at      datetime      NOT NULL DEFAULT GETDATE(),
        src           varchar(20)   NOT NULL,   -- inv_loc / lot / lot_bin_xref
        k             varchar(60)   NOT NULL,   -- location, lot id, or lot/bin
        qty_on_hand   decimal(19,6) NULL,       -- inv_loc/lot on hand; lot_bin_xref = qty_linked
        qty_allocated decimal(19,6) NULL,
        unit_cost     decimal(19,6) NULL,       -- inv_loc moving avg cost / lot sku_cost (falls back to inv_loc cost)
        value_est     decimal(19,4) NULL,       -- qty_on_hand * unit_cost (lot and inv_loc rows only)
        modified_by   varchar(60)   NULL,
        modified_at   datetime      NULL
    );

IF EXISTS (SELECT 1 FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE')
BEGIN
    IF @overwrite = 0
    BEGIN
        RAISERROR('A BEFORE snapshot already exists for this item/location. STOP: re-running would overwrite the record. Set @overwrite = 1 only if no rebuild has happened.', 16, 1);
        RETURN;
    END;
    DELETE ##RebuildSnap WHERE item_id = @item AND location_id = @loc;
END;

DECLARE @ilcost decimal(19,6) = (SELECT moving_average_cost FROM dbo.inv_loc WHERE inv_mast_uid = @uid AND location_id = @loc);

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated, unit_cost, value_est, modified_by, modified_at)
SELECT @item, @loc, 'BEFORE', 'inv_loc', CONVERT(varchar(10), il.location_id), il.qty_on_hand, il.qty_allocated,
       il.moving_average_cost, il.qty_on_hand * il.moving_average_cost, il.last_maintained_by, il.date_last_modified
FROM dbo.inv_loc il WHERE il.inv_mast_uid = @uid AND il.location_id = @loc;

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated, unit_cost, value_est, modified_by, modified_at)
SELECT @item, @loc, 'BEFORE', 'lot', l.lot, l.qty_on_hand, l.qty_allocated,
       COALESCE(l.sku_cost, @ilcost), l.qty_on_hand * COALESCE(l.sku_cost, @ilcost), l.last_maintained_by, l.date_last_modified
FROM dbo.lot l WHERE l.inv_mast_uid = @uid AND l.location_id = @loc AND (l.qty_on_hand <> 0 OR l.qty_allocated <> 0);

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated)
SELECT @item, @loc, 'BEFORE', 'lot_bin_xref', x.lot_cd + '/' + x.bin_cd, x.qty_linked, x.qty_allocated
FROM dbo.lot_bin_xref x
WHERE x.inv_mast_uid = @uid AND x.location_id = @loc AND (x.qty_linked <> 0 OR x.qty_allocated <> 0);

/* 1) lot-cost flag - Y = the rebuild changes inventory VALUE (no GL entry): journal needed. Read before you click Save. */
SELECT im.item_id, COALESCE(iml.use_lot_cost_as_inventory_cost, 'N') AS lot_cost_flag, im.track_lots
FROM dbo.inv_mast im LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = im.inv_mast_uid
WHERE im.inv_mast_uid = @uid;

/* 2) OPEN ORDER LINES still holding a lot on this item - a header that goes to 0 strands them (SA 58275 lesson).
      Check document_line_lot directly (qty_to_change <> 0), not just completed = 'N'. Run if any lot header is HIGH. */
SELECT d.document_type, d.document_no, d.line_no, d.lot_cd, d.qty_to_change, d.qty_applied
FROM dbo.document_line_lot d
WHERE d.document_type = 'OR' AND d.qty_to_change <> 0
  AND EXISTS (SELECT 1 FROM dbo.oe_line ol
              WHERE ol.order_no = d.document_no AND ol.line_no = d.line_no AND ol.inv_mast_uid = @uid)
  AND EXISTS (SELECT 1 FROM dbo.oe_line ol
              WHERE ol.order_no = d.document_no AND ol.line_no = d.line_no AND ol.ship_loc_id = @loc);

/* 3) the snapshot itself - copy/paste this */
SELECT item_id, location_id, phase, taken_at, src, k, qty_on_hand, qty_allocated, unit_cost, value_est, modified_by, modified_at
FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE' ORDER BY src, k;

/* 4) the numbers that matter: lot header vs bins. Gap <> 0 = this problem. Positive gap = header LOW (bins hold more). */
SELECT SUM(CASE WHEN src = 'lot'          THEN qty_on_hand END) AS lot_on_hand,
       SUM(CASE WHEN src = 'lot_bin_xref' THEN qty_on_hand END) AS bin_on_hand,
       SUM(CASE WHEN src = 'lot_bin_xref' THEN qty_on_hand END) - SUM(CASE WHEN src = 'lot' THEN qty_on_hand END) AS on_hand_gap,
       SUM(CASE WHEN src = 'lot'          THEN qty_on_hand - qty_allocated END) AS lot_free,
       SUM(CASE WHEN src = 'lot_bin_xref' THEN qty_on_hand - qty_allocated END) AS bin_free,
       SUM(CASE WHEN src = 'lot'          THEN value_est END)                   AS lot_value_est
FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE';
