/*
    SA 57563 - PO Writer column: swap 7 purchasing portals to their new .srd versions in PROD
    Server: P21.allsurfaces.com   DB: P21

    WHAT IT DOES (one transaction, same pattern Mark used in Play):
      1. renames the old element  -> '<name> OLD' / 'V0' / 'OLDEST'   (ak_portal_element = element name must be unique)
      2. creates a NEW element with the clean name pointing at the new datawindow
         (uid drawn from dbo.seq_portal_element - counter verified in sync: seq 329 = MAX(uid) 329 on 10/26)
      3. replaces the old element with the new one inside the portal (same portal_uid, same sequence_no)
    Roles are assigned on the PORTAL (portal_assignment.portal_uid), so no role work.

    BEFORE RUNNING: the 7 new .srd files must be on \\asp21fs1.ahi.local\Prod\Portals (copied 10/26, hash-matched to Play).
    Users must restart P21 to see the change (portal definitions cache at login).

    SAFE TO RE-RUN: @apply = 0 (default) does everything, shows the result, then ROLLS BACK. Set @apply = 1 to commit.
    If a swap was already done (new element already exists) the script stops with an error and changes nothing.
    ROLLBACK after commit: run SA-57563-Rollback-PoWriter-Portals-Prod.sql.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @apply BIT = 0;                       -- <<< 0 = dry run (rolls back), 1 = commit
DECLARE @user  VARCHAR(255) = 'mgoldyn';
DECLARE @lib   VARCHAR(255) = '\\asp21fs1\Prod\Portals';

IF DB_NAME() <> 'P21' THROW 50001, 'Run this in the P21 database on P21.allsurfaces.com (Prod).', 1;

DECLARE @map TABLE (
    seq            INT          NOT NULL,
    old_uid        INT          NOT NULL,   -- existing element (Prod uid)
    old_expected_dw VARCHAR(255) NOT NULL,  -- sanity check: what the old element points at today
    old_new_name   VARCHAR(255) NOT NULL,   -- what the old element is renamed to
    new_name       VARCHAR(255) NOT NULL,   -- clean name for the new element
    new_dw         VARCHAR(255) NOT NULL,   -- new datawindow (.srd base name)
    portal_name    VARCHAR(255) NOT NULL,   -- portal that holds the element
    new_uid        INT          NULL
);

INSERT INTO @map (seq, old_uid, old_expected_dw, old_new_name, new_name, new_dw, portal_name) VALUES
 (1, 285, 'br_open_po_v1',                                   'BR OPEN PO V1 OLD',                           'BR OPEN PO',                                  'br_open_po_v3',                                   'BR OPEN PO'),
 (2,  78, 'purchasing_open_po_management',                   'PURCH OPEN PO MGMT OLD',                      'PURCH OPEN PO MGMT',                          'purchasing_open_po_management_v2',                'PURCH OPEN PO MGMT'),
 (3,  81, 'purchasing_open_po_management_samples',           'PURCH OPEN PO MGMT SAMPLES ONLY V0',          'PURCH OPEN PO MGMT SAMPLES ONLY',             'purchasing_open_po_management_samples_v1',        'PURCH OPEN PO MGMT SAMPLES'),
 (4,  45, 'purchasing_open_backorders_nonsamples',           'PURCH OPEN BO NONSAMPLE OLD',                 'PURCH OPEN BO NONSAMPLE',                     'purchasing_open_backorders_nonsamples_v1',        'PURCH OPEN BACKORDERS'),
 (5, 328, 'purchasing_open_backorders_nonsamples_mine_v4',   'PURCHASING OPEN BACKORDERS NONSAMPLES MINE V4 OLD', 'PURCHASING OPEN BACKORDERS NONSAMPLES MINE', 'purchasing_open_backorders_nonsamples_mine_v5', 'PURCH OPEN BACKORDERS MINE NONSAMPLES'),
 (6, 323, 'purch_open_po_edi_ack_exceptions_v4',             'PURCH OPEN PO EDI ACK EXCEPTIONS V4',         'PURCH OPEN PO EDI ACK EXCEPTIONS',            'purch_open_po_edi_ack_exceptions_v5',             'PURCH EDI EXECPTIONS'),
 (7, 242, 'br_open_po_wo_directs_all',                       'BR OPEN PO WO DIRECTS ALL V0',                'BR OPEN PO WO DIRECTS ALL',                   'br_open_po_wo_directs_all_v1',                    'BR OPEN PO WO DIRECTS ALL');

-- Extra renames of unattached legacy elements that already hold a clean name we need (same as Play).
DECLARE @legacy TABLE (uid INT, expected_name VARCHAR(255), new_name VARCHAR(255));
INSERT INTO @legacy VALUES
 (241, 'BR OPEN PO',                           'BR OPEN PO OLDEST'),
 (302, 'PURCH OPEN PO EDI ACK EXCEPTIONS',     'PURCH OPEN PO EDI ACK EXCEPTIONS V0');

---------------------------------------------------------------------------------------------------
-- Pre-checks: stop (change nothing) if anything is not exactly as expected
---------------------------------------------------------------------------------------------------
IF EXISTS (SELECT 1 FROM @map m JOIN portal_element e ON e.portal_element_name = m.new_name
           WHERE e.portal_element_uid NOT IN (SELECT old_uid FROM @map) AND e.portal_element_uid NOT IN (SELECT uid FROM @legacy))
    THROW 50002, 'A new element name already exists on another element (swap may already be applied). Nothing changed.', 1;

IF EXISTS (SELECT 1 FROM @map m JOIN portal_user_defined u ON u.datawindow_name = m.new_dw)
    THROW 50003, 'A new datawindow is already registered on an element. Nothing changed.', 1;

IF EXISTS (SELECT 1 FROM @map m WHERE NOT EXISTS (
        SELECT 1 FROM portal_user_defined u WHERE u.portal_element_uid = m.old_uid AND u.datawindow_name = m.old_expected_dw))
    THROW 50004, 'An old element does not point at the expected datawindow. Nothing changed.', 1;

IF EXISTS (SELECT 1 FROM @map m WHERE (SELECT COUNT(*) FROM portal_x_portal_element x JOIN portal p ON p.portal_uid = x.portal_uid
                                     WHERE x.portal_element_uid = m.old_uid AND p.portal_name = m.portal_name) <> 1)
    THROW 50005, 'An old element is not in exactly one expected portal row. Nothing changed.', 1;

IF EXISTS (SELECT 1 FROM @legacy l WHERE NOT EXISTS (SELECT 1 FROM portal_element e WHERE e.portal_element_uid = l.uid AND e.portal_element_name = l.expected_name)
                                         OR EXISTS (SELECT 1 FROM portal_x_portal_element x WHERE x.portal_element_uid = l.uid))
    THROW 50006, 'A legacy element is missing, renamed or attached to a portal. Nothing changed.', 1;

---------------------------------------------------------------------------------------------------
-- Counter check BEFORE (read-only)
---------------------------------------------------------------------------------------------------
SELECT 'BEFORE' AS chk, (SELECT current_value FROM sys.sequences WHERE name = 'seq_portal_element') AS seq_portal_element,
       (SELECT MAX(portal_element_uid) FROM portal_element) AS max_uid;

BEGIN TRAN;

-- 1. rename legacy + old elements (names are unique, so this must precede the inserts)
UPDATE e SET portal_element_name = l.new_name, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_element e JOIN @legacy l ON l.uid = e.portal_element_uid;

UPDATE e SET portal_element_name = m.old_new_name, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_element e JOIN @map m ON m.old_uid = e.portal_element_uid
WHERE e.portal_element_name <> m.old_new_name;

-- 2. create new elements (uid from the P21 sequence) and their datawindow rows
DECLARE @ids TABLE (portal_element_uid INT, portal_element_name VARCHAR(255));
INSERT INTO portal_element (portal_element_uid, portal_element_name, classname, row_status_flag,
                            date_created, created_by, date_last_modified, last_maintained_by,
                            icon_name, portal_cd, report_metadata_uid)
OUTPUT inserted.portal_element_uid, inserted.portal_element_name INTO @ids
SELECT NEXT VALUE FOR dbo.seq_portal_element OVER (ORDER BY m.seq), m.new_name, 'n_cst_pe_user_def', 704,
       GETDATE(), @user, GETDATE(), @user, 'gears_32x32.png', 932, NULL
FROM @map m;

UPDATE m SET new_uid = i.portal_element_uid FROM @map m JOIN @ids i ON i.portal_element_name = m.new_name;

INSERT INTO portal_user_defined (portal_element_uid, datawindow_name, library_file, url, element_type,
                                 date_created, created_by, date_last_modified, last_maintained_by, bypass_theme)
SELECT m.new_uid, m.new_dw, @lib, NULL, 1054, GETDATE(), @user, GETDATE(), @user, 'N'
FROM @map m;

-- 3. swap the element inside the portal (same portal row, same sequence_no)
UPDATE x SET portal_element_uid = m.new_uid, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_x_portal_element x JOIN @map m ON m.old_uid = x.portal_element_uid;

---------------------------------------------------------------------------------------------------
-- Result (what the portals look like now) + counter check AFTER
---------------------------------------------------------------------------------------------------
SELECT m.seq, p.portal_name, x.sequence_no, e.portal_element_uid AS now_uid, e.portal_element_name AS now_element,
       u.datawindow_name AS now_datawindow, u.library_file, m.old_uid, m.old_new_name AS old_element_renamed_to
FROM @map m
JOIN portal_x_portal_element x ON x.portal_element_uid = m.new_uid
JOIN portal p ON p.portal_uid = x.portal_uid
JOIN portal_element e ON e.portal_element_uid = m.new_uid
JOIN portal_user_defined u ON u.portal_element_uid = m.new_uid
ORDER BY m.seq;

SELECT 'AFTER' AS chk, (SELECT current_value FROM sys.sequences WHERE name = 'seq_portal_element') AS seq_portal_element,
       (SELECT MAX(portal_element_uid) FROM portal_element) AS max_uid,
       (SELECT COUNT(*) FROM @map) AS portals_swapped;

IF @apply = 1
BEGIN
    COMMIT;
    SELECT 'COMMITTED - users restart P21 to see the new portals' AS result;
END
ELSE
BEGIN
    ROLLBACK;
    SELECT 'DRY RUN - rolled back, nothing changed (set @apply = 1 to commit)' AS result;
END
