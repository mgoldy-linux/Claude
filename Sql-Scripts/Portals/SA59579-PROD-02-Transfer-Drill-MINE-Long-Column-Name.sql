-- SA 59579 - PROD (P21 @ P21.allsurfaces.com). Run by Mark in SSMS. NOT yet run.
-- Makes the Transfer # on the CSR OPEN BO REQ DUE DATES MINE portal clickable. The Prod .srd names the column
-- asi_view_oe_line_transfer_transfer_no (InfoMaker auto-name), but drill row 153 is keyed to transfer_no, so the click does nothing.
-- This adds ONE dc_nav_drill row for the long column name, original window name only (no _v1). No .srd change.
-- Idempotent (NOT EXISTS). Identity column: IDENT_CURRENT must equal MAX before and after. Users reopen MINE afterwards.
USE P21;
GO
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_before, MAX(dc_nav_drill_uid) AS max_before, COUNT(*) AS rows_before FROM dbo.dc_nav_drill;

INSERT INTO dbo.dc_nav_drill
       (source_window, source_datawindow, source_field, dest_window, dest_datawindow, dest_field,
        row_status_flag, date_created, created_by, date_last_modified, last_maintained_by,
        type_cd, apply_drill_to_all_users, dest_window_name, source_data_field, navigation_type)
SELECT 'w_portal', 'udp_csr_open_bo_req_due_dates_mine', 'asi_view_oe_line_transfer_transfer_no', 'w_transfer_entry_sheet', 'd_transfer_entry_hdr', 'transfer_no',
       704, GETDATE(), 'mgoldyn', GETDATE(), 'mgoldyn',
       1418, 'Y', 'Transfer Entry', '', 3590
WHERE NOT EXISTS (SELECT 1 FROM dbo.dc_nav_drill d
                  WHERE d.source_window = 'w_portal' AND d.source_datawindow = 'udp_csr_open_bo_req_due_dates_mine'
                    AND d.source_field = 'asi_view_oe_line_transfer_transfer_no');

SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_after, MAX(dc_nav_drill_uid) AS max_after, COUNT(*) AS rows_after FROM dbo.dc_nav_drill;
-- expect ident_after = max_after = 155 and rows_after = rows_before + 1
SELECT dc_nav_drill_uid, source_datawindow, source_field, dest_window_name, row_status_flag
FROM   dbo.dc_nav_drill WHERE dest_window = 'w_transfer_entry_sheet' AND source_window = 'w_portal' ORDER BY dc_nav_drill_uid;
-- ROLLBACK: DELETE FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND source_datawindow='udp_csr_open_bo_req_due_dates_mine'
--           AND source_field='asi_view_oe_line_transfer_transfer_no';
