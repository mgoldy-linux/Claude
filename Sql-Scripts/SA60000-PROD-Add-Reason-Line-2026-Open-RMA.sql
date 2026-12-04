/* SA 60000 - PRODUCTION. Run in SSMS connected to ASP21DB1 (P21.allsurfaces.com), database P21.
   NOT run yet. Needs: Jessica's OK (given 12/3: open RMAs from this year), IT approval, Tony told, run AFTER HOURS.

   WHAT IT DOES
   Appends a blank "Reason: " line to existing RMA notes that are ALL of:
     - class RMA (notepad_class_id = 'RMA'), active (delete_flag N), no "Reason:" yet
     - start with "Original Order #" and also contain "Restock Fee:" then "Return Status:" in that order
       (the standard 3-line template - this is what Jessica was told)
     - on an RMA order (oe_hdr.rma_flag = Y), order_date >= 2026-01-01, NOT completed, NOT cancelled
   NOT touched: completed RMAs, RMA Credit Only (RMA-C), blank-class notes, notes that do not follow the 3-line template
   (Prod 12/3 had 3 such open 2026 notes: 2731258, 2752788, 2974430 - listed in step 2 for review, left alone).

   HOW IT IS SAFE
   - Refuses to run unless connected to ASP21DB1 / P21 (the data warehouse also has a database named P21).
   - Freezes the target ids in a temp table; backs those rows up in a PERMANENT table (kept until Jessica signs off).
   - Updates in batches of 50 notes, one short transaction per batch, so locks stay small (Prod bulk-update rule).
   - Idempotent: a note that already has "Reason:" is skipped, so a re-run changes nothing.
   - Stops (does nothing) if the target count is 0 or above @max_rows.
   - Only oe_hdr_notepad.note is changed (no triggers on that table, 12/3).
   Prod live count 12/3 (before the exact-3-lines rule): 134 started with "Original Order #", 131 follow the 3-line template. */

USE P21;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @max_rows int = 250;      -- safety ceiling; Prod measured 131 on 12/3. Raise only if Mark agrees.
DECLARE @batch    int = 50;
DECLARE @srv sysname = @@SERVERNAME, @db sysname = DB_NAME();

-- 0) GUARD: right server, right database
IF @srv <> 'ASP21DB1' OR @db <> 'P21'
BEGIN
    RAISERROR('STOP: not connected to Prod (ASP21DB1 / P21). Connected to %s / %s. Nothing was run.', 16, 1, @srv, @db);
    SET NOEXEC ON;     -- skip everything below
END

-- 1) TARGET LIST (frozen so preview, backup and update use the same ids)
IF OBJECT_ID('tempdb..#targets') IS NOT NULL DROP TABLE #targets;

SELECT n.note_id, n.order_no, CAST(0 AS bit) AS done
INTO   #targets
FROM   dbo.oe_hdr_notepad n
JOIN   dbo.oe_hdr h ON h.order_no = n.order_no
WHERE  n.notepad_class_id = 'RMA'
  AND  n.delete_flag = 'N'
  AND  n.note LIKE 'Original Order #%'
  AND  n.note NOT LIKE '%Reason:%'
  AND  CHARINDEX('Restock Fee:',   CAST(n.note AS varchar(max))) > CHARINDEX('Original Order #', CAST(n.note AS varchar(max)))
  AND  CHARINDEX('Return Status:', CAST(n.note AS varchar(max))) > CHARINDEX('Restock Fee:',    CAST(n.note AS varchar(max)))
  AND  h.rma_flag = 'Y'
  AND  h.order_date >= '20260101'
  AND  ISNULL(h.completed, 'N') <> 'Y'
  AND  ISNULL(h.cancel_flag, 'N') <> 'Y';

DECLARE @expected int = (SELECT COUNT(*) FROM #targets);
SELECT @@SERVERNAME AS server_name, DB_NAME() AS db, @expected AS target_notes,
       (SELECT COUNT(DISTINCT order_no) FROM #targets) AS target_orders;      -- expect about 131

IF @expected = 0 OR @expected > @max_rows
BEGIN
    RAISERROR('STOP: target count %d is 0 or above the ceiling %d. Nothing was changed.', 16, 1, @expected, @max_rows);
    SET NOEXEC ON;
END

-- 2) FOR REVIEW: open 2026 RMA notes that start with "Original Order #" but do NOT follow the 3-line template (left alone)
SELECT n.note_id, n.order_no, h.order_date, CAST(n.note AS varchar(300)) AS note_text
FROM   dbo.oe_hdr_notepad n
JOIN   dbo.oe_hdr h ON h.order_no = n.order_no
WHERE  n.notepad_class_id = 'RMA' AND n.delete_flag = 'N' AND n.note LIKE 'Original Order #%' AND n.note NOT LIKE '%Reason:%'
  AND  h.rma_flag = 'Y' AND h.order_date >= '20260101' AND ISNULL(h.completed,'N') <> 'Y' AND ISNULL(h.cancel_flag,'N') <> 'Y'
  AND  n.note_id NOT IN (SELECT note_id FROM #targets);

-- 3) PREVIEW (first 10 targets)
SELECT TOP (10) n.note_id, n.order_no, h.order_date, DATALENGTH(n.note) AS bytes_before, CAST(n.note AS varchar(200)) AS note_before
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id JOIN dbo.oe_hdr h ON h.order_no = n.order_no
ORDER  BY n.note_id;

-- 4) BACKUP of exactly these rows. PERMANENT: keep until Jessica signs off, then drop it on purpose.
IF OBJECT_ID('dbo.zz_sa60000_prod_notepad_backup_20261203') IS NULL
    SELECT n.* INTO dbo.zz_sa60000_prod_notepad_backup_20261203
    FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;
ELSE
BEGIN
    RAISERROR('STOP: backup table dbo.zz_sa60000_prod_notepad_backup_20261203 already exists (a previous run?). Look at it before running again. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END

DECLARE @backed int = (SELECT COUNT(*) FROM dbo.zz_sa60000_prod_notepad_backup_20261203);
IF @backed <> @expected
BEGIN
    RAISERROR('STOP: backup has %d rows but the target list has %d. Nothing was changed.', 16, 1, @backed, @expected);
    SET NOEXEC ON;
END

-- 5) UPDATE in batches of @batch notes, one transaction per batch
DECLARE @changed int = 0, @n int = 1;
WHILE @n > 0
BEGIN
    BEGIN TRAN;

    ;WITH b AS (SELECT TOP (@batch) note_id FROM #targets WHERE done = 0 ORDER BY note_id)
    UPDATE t SET t.done = 1 FROM #targets t JOIN b ON b.note_id = t.note_id;

    UPDATE n
    SET    n.note = CAST(n.note AS varchar(max)) + CHAR(13) + CHAR(10) + 'Reason: '
    FROM   dbo.oe_hdr_notepad n
    JOIN   #targets t ON t.note_id = n.note_id AND t.done = 1
    WHERE  n.note NOT LIKE '%Reason:%';          -- skips anything already done or edited meanwhile

    SET @n = @@ROWCOUNT;
    COMMIT TRAN;

    SET @changed += @n;
    IF EXISTS (SELECT 1 FROM #targets WHERE done = 0) SET @n = 1 ELSE SET @n = 0;
    WAITFOR DELAY '00:00:01';
END
PRINT 'Notes updated: ' + CAST(@changed AS varchar(10)) + ' of ' + CAST(@expected AS varchar(10)) + ' targeted.';

-- 6) VERIFY
SELECT SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 1 ELSE 0 END) AS now_with_reason,
       SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 0 ELSE 1 END) AS still_without,
       COUNT(*) AS targets
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;     -- expect still_without = 0

SELECT TOP (5) n.note_id, n.order_no, DATALENGTH(b.note) AS bytes_before, DATALENGTH(n.note) AS bytes_after, CAST(n.note AS varchar(200)) AS note_after
FROM   dbo.oe_hdr_notepad n JOIN dbo.zz_sa60000_prod_notepad_backup_20261203 b ON b.note_id = n.note_id ORDER BY n.note_id;

SET NOEXEC OFF;
GO

/* ROLLBACK (restore the original note text from the backup; run only if Mark/Jessica ask):
UPDATE n SET n.note = b.note
FROM dbo.oe_hdr_notepad n JOIN dbo.zz_sa60000_prod_notepad_backup_20261203 b ON b.note_id = n.note_id;
-- Keep the backup table until Jessica signs off; then: DROP TABLE dbo.zz_sa60000_prod_notepad_backup_20261203;
*/
