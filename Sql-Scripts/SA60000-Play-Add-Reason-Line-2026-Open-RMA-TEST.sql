/* SA 60000 - TEST ONLY, P21Play on P21Dev.allsurfaces.com. NEVER run in Prod without IT approval + Tony told.
   Adds a blank "Reason: " line to existing RMA notes that are:
     - class RMA (notepad_class_id = 'RMA'), active (delete_flag N), note starts with "Original Order #", no "Reason:" yet
     - on an RMA order (oe_hdr.rma_flag = Y)
     - order_date in 2026 (>= 2026-01-01)
     - OPEN = order not completed (oe_hdr.completed <> Y) and not cancelled
   Expected in Play 12/2: 137 notes / 137 orders (measured read-only). The script rolls back if the update count
   differs from the target list, so a changed Play can't silently update a different set.
   RMA-C (Credit Only) and blank-class notes are NOT touched.
   Play has live outbound email: this only touches oe_hdr_notepad, no RMA is saved/completed. */

USE P21Play;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

-- 1) TARGET LIST (frozen into a temp table so preview, backup and update all use the same ids)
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
  AND  h.order_date >= '20260101'
  AND  ISNULL(h.completed, 'N') <> 'Y'
  AND  ISNULL(h.cancel_flag, 'N') <> 'Y';

DECLARE @expected int = (SELECT COUNT(*) FROM #targets);
SELECT @expected AS target_notes, COUNT(DISTINCT order_no) AS target_orders FROM #targets;   -- expect 137 / 137 in Play 12/2

-- 2) PREVIEW (first 10)
SELECT TOP (10) n.note_id, n.order_no, h.order_date, h.completed, DATALENGTH(n.note) AS bytes_before,
       CAST(n.note AS varchar(200)) AS note_before
FROM   dbo.oe_hdr_notepad n
JOIN   #targets t ON t.note_id = n.note_id
JOIN   dbo.oe_hdr h ON h.order_no = n.order_no
ORDER  BY n.note_id;

-- 3) BACKUP of exactly these rows (rollback source). Drop it when the test is done.
IF OBJECT_ID('dbo.zz_sa60000_notepad_backup_2026open') IS NULL
    SELECT n.* INTO dbo.zz_sa60000_notepad_backup_2026open
    FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;
ELSE
    PRINT 'Backup table already exists - NOT overwritten. Drop it first if this is a new run.';

-- 4) UPDATE in a transaction: commits only if the count equals the target list
BEGIN TRAN;

UPDATE n
SET    n.note = CAST(n.note AS varchar(max)) + CHAR(13) + CHAR(10) + 'Reason: '
FROM   dbo.oe_hdr_notepad n
JOIN   #targets t ON t.note_id = n.note_id
WHERE  n.note NOT LIKE '%Reason:%';          -- idempotent: a second run changes 0 rows

DECLARE @changed int = @@ROWCOUNT;

IF @changed = @expected
BEGIN
    COMMIT TRAN;
    PRINT 'Committed ' + CAST(@changed AS varchar(10)) + ' rows.';
END
ELSE
BEGIN
    ROLLBACK TRAN;
    PRINT 'Changed ' + CAST(@changed AS varchar(10)) + ' but expected ' + CAST(@expected AS varchar(10)) + ' - rolled back, nothing changed.';
END

-- 5) VERIFY: expect all target notes now contain Reason:, 0 without
SELECT SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 1 ELSE 0 END) AS now_with_reason,
       SUM(CASE WHEN n.note LIKE '%Reason:%' THEN 0 ELSE 1 END) AS still_without
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id;

SELECT TOP (5) n.note_id, n.order_no, DATALENGTH(n.note) AS bytes_after, CAST(n.note AS varchar(200)) AS note_after
FROM   dbo.oe_hdr_notepad n JOIN #targets t ON t.note_id = n.note_id ORDER BY n.note_id;
GO

/* ROLLBACK (restore from the backup):
UPDATE n SET n.note = b.note
FROM dbo.oe_hdr_notepad n JOIN dbo.zz_sa60000_notepad_backup_2026open b ON b.note_id = n.note_id;
-- then: DROP TABLE dbo.zz_sa60000_notepad_backup_2026open;
*/

/* Prod version: same logic, but only after Jessica picks the scope, with IT approval, tell Tony, run after hours,
   and in small batches (e.g. TOP (250) per loop with a pause), not one transaction. Count in Prod first. */
