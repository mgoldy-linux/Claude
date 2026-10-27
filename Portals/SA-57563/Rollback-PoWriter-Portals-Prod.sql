/*
    SA 57563 - ROLLBACK of Deploy-PoWriter-Portals-Prod.sql
    Server: P21.allsurfaces.com   DB: P21

    Puts every portal back on its OLD element, restores the old element names, and deletes the 7 new elements.
    The old .srd files were never touched, so nothing else is needed. Users restart P21 to see the change.
    The sequence seq_portal_element stays advanced (harmless gaps).

    @apply = 0 (default) = dry run, rolls back. Set @apply = 1 to commit.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @apply BIT = 0;                       -- <<< 0 = dry run, 1 = commit
DECLARE @user  VARCHAR(255) = 'mgoldyn';

IF DB_NAME() <> 'P21' THROW 50001, 'Run this in the P21 database on P21.allsurfaces.com (Prod).', 1;

DECLARE @map TABLE (old_uid INT, old_name VARCHAR(255), new_dw VARCHAR(255), new_uid INT NULL);
INSERT INTO @map (old_uid, old_name, new_dw) VALUES
 (285, 'BR OPEN PO V1',                                   'br_open_po_v3'),
 ( 78, 'PURCH OPEN PO MGMT',                              'purchasing_open_po_management_v2'),
 ( 81, 'PURCH OPEN PO MGMT SAMPLES ONLY',                 'purchasing_open_po_management_samples_v1'),
 ( 45, 'PURCH OPEN BO NONSAMPLE',                         'purchasing_open_backorders_nonsamples_v1'),
 (328, 'PURCHASING OPEN BACKORDERS NONSAMPLES MINE V4',   'purchasing_open_backorders_nonsamples_mine_v5'),
 (323, 'PURCH OPEN PO EDI ACK EXCEPTIONS V4',             'purch_open_po_edi_ack_exceptions_v5'),
 (242, 'BR OPEN PO WO DIRECTS ALL',                       'br_open_po_wo_directs_all_v1');

DECLARE @legacy TABLE (uid INT, name_now VARCHAR(255), name_before VARCHAR(255));
INSERT INTO @legacy VALUES
 (241, 'BR OPEN PO OLDEST',                    'BR OPEN PO'),
 (302, 'PURCH OPEN PO EDI ACK EXCEPTIONS V0',  'PURCH OPEN PO EDI ACK EXCEPTIONS');

UPDATE m SET new_uid = u.portal_element_uid FROM @map m JOIN portal_user_defined u ON u.datawindow_name = m.new_dw;

IF EXISTS (SELECT 1 FROM @map WHERE new_uid IS NULL)
    THROW 50002, 'A new element was not found (deploy not applied, or already rolled back). Nothing changed.', 1;
IF EXISTS (SELECT 1 FROM @map m WHERE NOT EXISTS (SELECT 1 FROM portal_x_portal_element x WHERE x.portal_element_uid = m.new_uid))
    THROW 50003, 'A new element is not in a portal. Nothing changed.', 1;

BEGIN TRAN;

-- 1. put the portals back on the old elements
UPDATE x SET portal_element_uid = m.old_uid, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_x_portal_element x JOIN @map m ON m.new_uid = x.portal_element_uid;

-- 2. delete the new elements (datawindow row first)
DELETE u FROM portal_user_defined u JOIN @map m ON m.new_uid = u.portal_element_uid;
DELETE e FROM portal_element e JOIN @map m ON m.new_uid = e.portal_element_uid;

-- 3. restore the original names (the clean names are free again after step 2)
UPDATE e SET portal_element_name = m.old_name, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_element e JOIN @map m ON m.old_uid = e.portal_element_uid;
UPDATE e SET portal_element_name = l.name_before, date_last_modified = GETDATE(), last_maintained_by = @user
FROM portal_element e JOIN @legacy l ON l.uid = e.portal_element_uid;

SELECT p.portal_name, x.sequence_no, e.portal_element_uid, e.portal_element_name, u.datawindow_name
FROM @map m
JOIN portal_x_portal_element x ON x.portal_element_uid = m.old_uid
JOIN portal p ON p.portal_uid = x.portal_uid
JOIN portal_element e ON e.portal_element_uid = m.old_uid
JOIN portal_user_defined u ON u.portal_element_uid = m.old_uid
ORDER BY p.portal_name;

IF @apply = 1 BEGIN COMMIT; SELECT 'ROLLED BACK - users restart P21' AS result; END
ELSE BEGIN ROLLBACK; SELECT 'DRY RUN - nothing changed (set @apply = 1 to commit)' AS result; END
