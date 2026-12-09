/* Lot-header rebuild - AFTER snapshot + diff (SA 61141, same class as SA 58275). READ-ONLY on P21 data.
   Run on PROD in the SAME SSMS window as script 1, after the rebuild has been Saved. Set the same @item and @loc.
   Re-run after each Retrieve/Save pass - it replaces the previous AFTER rows for that item each time.
   If script 1's window was closed, ##RebuildSnap is gone: compare by eye against the BEFORE you pasted into the ticket. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @item varchar(40)   = 'CBT900876E',   -- <<< same item as script 1
        @loc  decimal(19,0) = 342;            -- <<< same location

DECLARE @uid int = (SELECT inv_mast_uid FROM dbo.inv_mast WHERE item_id = @item);
IF @uid IS NULL BEGIN RAISERROR('Item %s not found in inv_mast.', 16, 1, @item); RETURN; END;

IF OBJECT_ID('tempdb..##RebuildSnap') IS NULL
   OR NOT EXISTS (SELECT 1 FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE')
BEGIN
    RAISERROR('No BEFORE snapshot for this item/location - run script 1 first, in this same window.', 16, 1);
    RETURN;
END;

DELETE ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'AFTER';

DECLARE @ilcost decimal(19,6) = (SELECT moving_average_cost FROM dbo.inv_loc WHERE inv_mast_uid = @uid AND location_id = @loc);

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated, unit_cost, value_est, modified_by, modified_at)
SELECT @item, @loc, 'AFTER', 'inv_loc', CONVERT(varchar(10), il.location_id), il.qty_on_hand, il.qty_allocated,
       il.moving_average_cost, il.qty_on_hand * il.moving_average_cost, il.last_maintained_by, il.date_last_modified
FROM dbo.inv_loc il WHERE il.inv_mast_uid = @uid AND il.location_id = @loc;

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated, unit_cost, value_est, modified_by, modified_at)
SELECT @item, @loc, 'AFTER', 'lot', l.lot, l.qty_on_hand, l.qty_allocated,
       COALESCE(l.sku_cost, @ilcost), l.qty_on_hand * COALESCE(l.sku_cost, @ilcost), l.last_maintained_by, l.date_last_modified
FROM dbo.lot l WHERE l.inv_mast_uid = @uid AND l.location_id = @loc AND (l.qty_on_hand <> 0 OR l.qty_allocated <> 0);

INSERT ##RebuildSnap (item_id, location_id, phase, src, k, qty_on_hand, qty_allocated)
SELECT @item, @loc, 'AFTER', 'lot_bin_xref', x.lot_cd + '/' + x.bin_cd, x.qty_linked, x.qty_allocated
FROM dbo.lot_bin_xref x
WHERE x.inv_mast_uid = @uid AND x.location_id = @loc AND (x.qty_linked <> 0 OR x.qty_allocated <> 0);

/* 1) side-by-side diff, every row, CHANGED flagged */
SELECT COALESCE(b.src, a.src) AS src, COALESCE(b.k, a.k) AS k,
       b.qty_on_hand AS on_hand_before, a.qty_on_hand AS on_hand_after, a.qty_on_hand - b.qty_on_hand AS on_hand_delta,
       b.qty_allocated AS alloc_before, a.qty_allocated AS alloc_after,
       b.unit_cost AS cost_before, a.unit_cost AS cost_after,
       b.value_est AS value_before, a.value_est AS value_after,
       CASE WHEN ISNULL(b.qty_on_hand,-1) <> ISNULL(a.qty_on_hand,-1)
              OR ISNULL(b.qty_allocated,-1) <> ISNULL(a.qty_allocated,-1)
              OR ISNULL(b.unit_cost,-1) <> ISNULL(a.unit_cost,-1) THEN '<< CHANGED' ELSE '' END AS changed
FROM (SELECT * FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE') b
FULL JOIN (SELECT * FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'AFTER') a
       ON a.src = b.src AND a.k = b.k
ORDER BY COALESCE(b.src, a.src), COALESCE(b.k, a.k);

/* 2) the numbers that matter, before vs after: on-hand gap should be 0 after; value change = the JOURNAL number
      (lot rows, on hand x unit cost; negative = inventory value goes DOWN, no GL entry is posted) */
SELECT ph.phase,
       SUM(CASE WHEN s.src = 'lot'          THEN s.qty_on_hand END) AS lot_on_hand,
       SUM(CASE WHEN s.src = 'lot_bin_xref' THEN s.qty_on_hand END) AS bin_on_hand,
       SUM(CASE WHEN s.src = 'lot_bin_xref' THEN s.qty_on_hand END) - SUM(CASE WHEN s.src = 'lot' THEN s.qty_on_hand END) AS on_hand_gap,
       SUM(CASE WHEN s.src = 'lot'          THEN s.qty_on_hand - s.qty_allocated END) AS lot_free,
       SUM(CASE WHEN s.src = 'lot_bin_xref' THEN s.qty_on_hand - s.qty_allocated END) AS bin_free,
       SUM(CASE WHEN s.src = 'lot'          THEN s.value_est END) AS lot_value_est
FROM (VALUES ('BEFORE'), ('AFTER')) ph(phase)
JOIN ##RebuildSnap s ON s.phase = ph.phase AND s.item_id = @item AND s.location_id = @loc
GROUP BY ph.phase ORDER BY ph.phase DESC;

SELECT SUM(CASE WHEN phase = 'AFTER' AND src = 'lot' THEN value_est END)
     - SUM(CASE WHEN phase = 'BEFORE' AND src = 'lot' THEN value_est END) AS est_value_change_for_journal
FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc;

/* 3) did the rebuild move any bin rows? (expect none - it fixes the lot header) */
SELECT TOP (20) a.sql_current_timestamp, a.last_maintained_by, a.action_type, a.bin_cd,
       a.qty_linked_before, a.qty_linked_after, a.qty_allocated_before, a.qty_allocated_after
FROM dbo.lot_bin_xref_audit a
WHERE a.inv_mast_uid = @uid AND a.location_id = @loc
  AND a.sql_current_timestamp >= (SELECT MIN(taken_at) FROM ##RebuildSnap WHERE item_id = @item AND location_id = @loc AND phase = 'BEFORE')
ORDER BY a.lot_bin_xref_audit_uid DESC;

/* 4) the system's own value-rebuild log (rows exist only if the run moved value). Column names unverified, so it runs
      dynamically and reports instead of failing. This is the authoritative amount for the journal; compare to step 2. */
BEGIN TRY
    EXEC sp_executesql N'
    SELECT TOP (20) d.* FROM dbo.item_rebuild_inventory_value_delta d
    WHERE d.inv_mast_uid = @uid ORDER BY 1 DESC;', N'@uid int', @uid = @uid;
END TRY
BEGIN CATCH
    SELECT 'item_rebuild_inventory_value_delta query failed: ' + ERROR_MESSAGE() AS note;
END CATCH;

/* 5) pass / fail: lot header on hand must equal the bin total (works for header LOW and header HIGH) */
SELECT CASE WHEN ISNULL((SELECT SUM(qty_on_hand) FROM ##RebuildSnap WHERE item_id=@item AND location_id=@loc AND phase='AFTER' AND src='lot'),0)
                = ISNULL((SELECT SUM(qty_on_hand) FROM ##RebuildSnap WHERE item_id=@item AND location_id=@loc AND phase='AFTER' AND src='lot_bin_xref'),0)
            THEN 'PASS - lot header on hand now equals the bins. Next: have the user retry the commit, and record the value change for the journal.'
            ELSE 'NOT YET - header still differs from the bins. Run another Retrieve/Save pass, then re-run this script.'
       END AS result;
