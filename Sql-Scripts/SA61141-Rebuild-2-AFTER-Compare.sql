/* SA 61141 - AFTER snapshot + diff. READ-ONLY on P21 data. Run on PROD, in the SAME SSMS window as script 1,
   after Rebuild Inventory Quantities (extended + allow inventory value) has been Saved. Re-run it after each
   Retrieve/Save pass - it replaces the previous AFTER rows each time.

   If script 1's window was closed, ##SA61141_snap is gone: paste the BEFORE result set into the ticket and
   compare by eye against section 2 below. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @uid int = 127844, @loc decimal(19,0) = 342;

IF OBJECT_ID('tempdb..##SA61141_snap') IS NULL
BEGIN
    RAISERROR('##SA61141_snap not found - run script 1 (BEFORE) first, in this same window.', 16, 1);
    RETURN;
END;

DELETE ##SA61141_snap WHERE phase = 'AFTER';

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated, cost, modified_by, modified_at)
SELECT 'AFTER', 'inv_loc', CONVERT(varchar(10), il.location_id), il.qty_on_hand, il.qty_allocated,
       il.moving_average_cost, il.last_maintained_by, il.date_last_modified
FROM dbo.inv_loc il WHERE il.inv_mast_uid = @uid AND il.location_id = @loc;

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated, cost, modified_by, modified_at)
SELECT 'AFTER', 'lot', l.lot, l.qty_on_hand, l.qty_allocated, l.sku_cost, l.last_maintained_by, l.date_last_modified
FROM dbo.lot l WHERE l.inv_mast_uid = @uid AND l.location_id = @loc;

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated)
SELECT 'AFTER', 'lot_bin_xref', x.lot_cd + '/' + x.bin_cd, x.qty_linked, x.qty_allocated
FROM dbo.lot_bin_xref x
WHERE x.inv_mast_uid = @uid AND x.location_id = @loc AND (x.qty_linked <> 0 OR x.qty_allocated <> 0);

/* 1) side-by-side diff - every row, with a CHANGED flag */
SELECT COALESCE(b.src, a.src) AS src, COALESCE(b.k, a.k) AS k,
       b.qty_on_hand AS on_hand_before, a.qty_on_hand AS on_hand_after, a.qty_on_hand - b.qty_on_hand AS on_hand_delta,
       b.qty_allocated AS alloc_before, a.qty_allocated AS alloc_after,
       b.cost AS cost_before, a.cost AS cost_after,
       CASE WHEN ISNULL(b.qty_on_hand,-1) <> ISNULL(a.qty_on_hand,-1)
              OR ISNULL(b.qty_allocated,-1) <> ISNULL(a.qty_allocated,-1)
              OR ISNULL(b.cost,-1) <> ISNULL(a.cost,-1) THEN '<< CHANGED' ELSE '' END AS changed
FROM (SELECT * FROM ##SA61141_snap WHERE phase = 'BEFORE') b
FULL JOIN (SELECT * FROM ##SA61141_snap WHERE phase = 'AFTER') a ON a.src = b.src AND a.k = b.k
ORDER BY COALESCE(b.src, a.src), COALESCE(b.k, a.k);

/* 2) the number that matters. Before: lot 0 free vs bins 584.273. After: both should be 584.273 */
SELECT ph.phase,
       SUM(CASE WHEN s.src = 'lot'          THEN s.qty_on_hand - s.qty_allocated END) AS lot_free_sf,
       SUM(CASE WHEN s.src = 'lot_bin_xref' THEN s.qty_on_hand - s.qty_allocated END) AS bin_free_sf,
       SUM(CASE WHEN s.src = 'lot'          THEN s.qty_on_hand - s.qty_allocated END) / 34.369 AS lot_free_ct
FROM (VALUES ('BEFORE'), ('AFTER')) ph(phase)
JOIN ##SA61141_snap s ON s.phase = ph.phase
GROUP BY ph.phase ORDER BY ph.phase DESC;

/* 3) did the rebuild move any bin rows? (should be none - it only fixes the lot header) */
SELECT TOP (20) a.sql_current_timestamp, a.last_maintained_by, a.action_type, a.bin_cd,
       a.qty_linked_before, a.qty_linked_after, a.qty_allocated_before, a.qty_allocated_after
FROM dbo.lot_bin_xref_audit a
WHERE a.inv_mast_uid = @uid AND a.location_id = @loc
  AND a.sql_current_timestamp >= (SELECT MIN(taken_at) FROM ##SA61141_snap WHERE phase = 'BEFORE')
ORDER BY a.lot_bin_xref_audit_uid DESC;

/* 4) value-rebuild log: rows exist ONLY if the run moved inventory value (lot-cost items). Column names unverified,
      so it runs dynamically and reports instead of failing. */
BEGIN TRY
    EXEC sp_executesql N'
    SELECT TOP (20) d.* FROM dbo.item_rebuild_inventory_value_delta d
    WHERE d.inv_mast_uid = @uid ORDER BY 1 DESC;', N'@uid int', @uid = @uid;
END TRY
BEGIN CATCH
    SELECT 'item_rebuild_inventory_value_delta query failed: ' + ERROR_MESSAGE() AS note;
END CATCH;

/* 5) pass/fail */
SELECT CASE WHEN (SELECT SUM(qty_on_hand - qty_allocated) FROM ##SA61141_snap WHERE phase='AFTER' AND src='lot')
                = (SELECT SUM(qty_on_hand - qty_allocated) FROM ##SA61141_snap WHERE phase='AFTER' AND src='lot_bin_xref')
            THEN 'PASS - lot header free qty now equals bin free qty. Next: test-commit 2 CT on order 6307851.'
            ELSE 'NOT YET - lot header still differs from bins. Run another Retrieve/Save pass, then re-run this script.'
       END AS result;
