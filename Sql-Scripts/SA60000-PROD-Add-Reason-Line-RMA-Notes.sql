/* SA 60000 - PROD backfill: add a blank "Reason: " line to existing RMA order notes.
   Server: P21.allsurfaces.com  Database: P21        (Prod - run in SSMS, after hours)
   Approved by Jessica Martin 12/3. Needs: IT approval noted, Tony told, Mark runs it.

   WHAT IT TOUCHES (same rules as the Play test, which worked on 5 notes and was written for 137):
     - oe_hdr_notepad, notepad_class_id = 'RMA', delete_flag N, note starts "Original Order #", no "Reason:" yet
     - order is an RMA (oe_hdr.rma_flag = Y), not cancelled
     - scope set by the two variables below (default = 2026 orders that are still OPEN, same as the Play test)
     - RMA-C (Credit Only) and blank-class notes are NOT touched.
   Only oe_hdr_notepad is updated. No order is saved or completed, so no alerts/emails fire from this.

   HOW TO RUN
     Step 1: run with @dry_run = 1 (default). It only COUNTS and previews. Write down the count.
     Step 2: set @dry_run = 0 and @max_expected = the count from step 1 (plus a little slack if you like).
             The script refuses to run if the live count is bigger than @max_expected.
     It backs up the target rows first, then updates in batches of 250, each batch its own short transaction,
     with a 2 second pause so it never holds locks for long (see feedback: Prod bulk updates in small chunks).
     Safe to re-run: a note that already has "Reason:" is never touched again. */

SET NOCOUNT ON;
SET XACT_ABORT ON;
USE P21;

DECLARE @dry_run       bit  = 1;            -- 1 = count + preview only. Set 0 to update.
DECLARE @max_expected  int  = 0;            -- step 2: put the step 1 count here
DECLARE @from_date     date = '20260101';   -- scope: order_date on/after this
DECLARE @open_only     bit  = 1;            -- 1 = only orders not completed. 0 = completed ones too (bigger set)
DECLARE @batch         int  = 250;

IF DB_NAME() <> 'P21'
BEGIN RAISERROR('Wrong database - stop.', 16, 1); RETURN; END

-- 1) frozen target list
IF OBJECT_ID('tempdb..#targets') IS NOT NULL DROP TABLE #targets;
SELECT n.note_id, n.order_no
INTO   #targets
FROM   dbo.oe_hdr_notepad n
JOIN   dbo.oe_hdr h ON h.order_no = n.order_no
WHERE  n.notepad_class_id = 'RMA'
  AND  n.delete_flag = 'N'
  AND  n.note LIKE 'Original Order #%'
  AND  n.note NOT LIKE '%Reason:%'
  AND  h.rma_flag = 'Y'
  AND  h.order_date >= @from_date
  AND  ISNULL(h.cancel_flag, 'N') <> 'Y'
  AND  (@open_only = 0 OR ISNULL(h.completed, 'N') <> 'Y');

CREATE UNIQUE CLUSTERED INDEX ix_t ON #targets (note_id);
DECLARE @n int = (SELECT COUNT(*) FROM #targets);
SELECT @n AS target_notes, COUNT(DISTINCT order_no) AS target_orders, @from_date AS from_date, @open_only AS open_only FROM #targets;

SELECT TOP (10) n.note_id, n.order_no, h.order_date, h.completed, DATALENGTH(n.note) AS bytes_before,
       CAST(n.note AS varchar(200)) AS note_before
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id JOIN dbo.oe_hdr h ON h.order_no = n.order_no
ORDER  BY n.note_id;

IF @dry_run = 1 BEGIN PRINT 'DRY RUN - nothing changed. Set @dry_run = 0 and @max_expected to run.'; RETURN; END
IF @n = 0 BEGIN PRINT 'Nothing to do.'; RETURN; END
IF @n > @max_expected
BEGIN RAISERROR('Live count %d is more than @max_expected - stop and look.', 16, 1, @n); RETURN; END

-- 2) backup exactly these rows (rollback source); never overwrite an existing one
IF OBJECT_ID('dbo.zz_sa60000_prod_notepad_backup') IS NULL
    SELECT n.* INTO dbo.zz_sa60000_prod_notepad_backup
    FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;
ELSE
BEGIN RAISERROR('Backup table zz_sa60000_prod_notepad_backup already exists - check it, drop it, then re-run.', 16, 1); RETURN; END

-- 3) batches
DECLARE @done int = 0, @rows int = 1;
WHILE @rows > 0
BEGIN
    BEGIN TRAN;
    UPDATE TOP (@batch) n
    SET    n.note = CAST(n.note AS varchar(max)) + CHAR(13) + CHAR(10) + 'Reason: '
    FROM   dbo.oe_hdr_notepad n
    JOIN   #targets t ON t.note_id = n.note_id
    WHERE  n.note NOT LIKE '%Reason:%';
    SET @rows = @@ROWCOUNT;
    COMMIT TRAN;
    SET @done += @rows;
    IF @rows > 0 BEGIN PRINT 'Updated so far: ' + CAST(@done AS varchar(10)); WAITFOR DELAY '00:00:02'; END
END

-- 4) verify: expect still_without = 0
SELECT SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 1 ELSE 0 END) AS now_with_reason,
       SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 0 ELSE 1 END) AS still_without,
       @done AS updated_by_this_run
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;

/* ROLLBACK (restore from backup), then drop it:
UPDATE n SET n.note = b.note
FROM dbo.oe_hdr_notepad n JOIN dbo.zz_sa60000_prod_notepad_backup b ON b.note_id = n.note_id;
-- DROP TABLE dbo.zz_sa60000_prod_notepad_backup;
*/
