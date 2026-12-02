/* SA 60000 - TEST ONLY, P21Play on P21Dev.allsurfaces.com. NEVER run in Prod without IT approval.
   Adds a blank "Reason: " line to 5 existing RMA notes that start with "Original Order #"
   (Jessica's ask: Reason line on existing RMA notes). Pinned to 5 note_ids found 12/2.
   Play has live outbound email: this only touches oe_hdr_notepad, no RMA is saved/completed.
   Test afterwards: open one of the 5 orders in RMA Entry, edit the note, save -> confirm no stuck popup. */

USE P21Play;
GO

-- 1) PREVIEW: expect exactly 5 rows, all with no 'Reason:' yet
SELECT n.note_id, n.order_no, n.notepad_class_id, n.delete_flag, DATALENGTH(n.note) AS bytes_before,
       CAST(n.note AS varchar(200)) AS note_before
FROM dbo.oe_hdr_notepad n
WHERE n.note_id IN (2961375, 2961065, 2961067, 2960609, 2959941)
  AND n.note LIKE 'Original Order #%'
  AND n.note NOT LIKE '%Reason:%';
GO

-- 2) BACKUP of the 5 rows (rollback source). Drop it when the test is done.
IF OBJECT_ID('dbo.zz_sa60000_notepad_backup') IS NULL
    SELECT n.* INTO dbo.zz_sa60000_notepad_backup
    FROM dbo.oe_hdr_notepad n
    WHERE n.note_id IN (2961375, 2961065, 2961067, 2960609, 2959941);
GO

-- 3) UPDATE in a transaction: commits only if exactly 5 rows changed
BEGIN TRAN;

UPDATE n
SET    n.note = CAST(n.note AS varchar(max)) + CHAR(13) + CHAR(10) + 'Reason: '
FROM   dbo.oe_hdr_notepad n
WHERE  n.note_id IN (2961375, 2961065, 2961067, 2960609, 2959941)
  AND  n.note LIKE 'Original Order #%'
  AND  n.note NOT LIKE '%Reason:%';

IF @@ROWCOUNT = 5
BEGIN
    COMMIT TRAN;
    PRINT 'Committed 5 rows.';
END
ELSE
BEGIN
    ROLLBACK TRAN;
    PRINT 'Row count was not 5 - rolled back, nothing changed.';
END
GO

-- 4) VERIFY
SELECT n.note_id, n.order_no, DATALENGTH(n.note) AS bytes_after, CAST(n.note AS varchar(200)) AS note_after
FROM dbo.oe_hdr_notepad n
WHERE n.note_id IN (2961375, 2961065, 2961067, 2960609, 2959941);
GO

/* ROLLBACK (restore the 5 notes from the backup):
UPDATE n SET n.note = b.note
FROM dbo.oe_hdr_notepad n JOIN dbo.zz_sa60000_notepad_backup b ON b.note_id = n.note_id;
-- then: DROP TABLE dbo.zz_sa60000_notepad_backup;
*/
