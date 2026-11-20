-- SA 59579 - STEP 3 (Play only): make the new Transfer # column clickable -> opens Transfer Entry.
-- A portal column click-through is NOT in the .srd; it is a row in dc_nav_drill (same pattern as uid 30 = order #
-- on the MINE portal -> Order Entry, and uid 116 = transfer_no -> Transfer Entry).
-- The DataWindow column must be named exactly transfer_no (the view/SQL alias is transfer_no).
-- Rows are inert until the portal has that column, so it is safe to run before the .srd is rebuilt.
-- Idempotent: re-running adds nothing. Run on P21Dev.allsurfaces.com / P21Play.
USE P21Play;
GO
-- counter check BEFORE (dc_nav_drill_uid is an IDENTITY column: IDENT_CURRENT must equal MAX, no triggers)
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_before, MAX(dc_nav_drill_uid) AS max_before, COUNT(*) AS rows_before FROM dbo.dc_nav_drill;

;WITH wanted(source_datawindow) AS (
    SELECT 'udp_csr_open_order_team'            UNION ALL   -- CSR OPEN ORDER TEAM
    SELECT 'udp_csr_open_bo_req_due_dates_mine' UNION ALL   -- CSR OPEN BO REQ DUE DATES MINE
    SELECT 'udp_csr_open_bo_req_due_dates'                  -- CSR OPEN BO REQ DUE DATES ALL  (drop this line if ALL is out of scope)
)
INSERT INTO dbo.dc_nav_drill
       (source_window, source_datawindow, source_field, dest_window, dest_datawindow, dest_field,
        row_status_flag, date_created, created_by, date_last_modified, last_maintained_by,
        type_cd, apply_drill_to_all_users, dest_window_name, source_data_field, navigation_type)
SELECT 'w_portal', w.source_datawindow, 'transfer_no', 'w_transfer_entry_sheet', 'd_transfer_entry_hdr', 'transfer_no',
       704, GETDATE(), 'mgoldyn', GETDATE(), 'mgoldyn',
       1418, 'Y', 'Transfer Entry', '', 3590
FROM   wanted w
WHERE  NOT EXISTS (SELECT 1 FROM dbo.dc_nav_drill d
                   WHERE d.source_window = 'w_portal' AND d.source_datawindow = w.source_datawindow
                     AND d.source_field = 'transfer_no');

-- counter check AFTER
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_after, MAX(dc_nav_drill_uid) AS max_after, COUNT(*) AS rows_after FROM dbo.dc_nav_drill;
SELECT dc_nav_drill_uid, source_datawindow, source_field, dest_window_name, row_status_flag
FROM   dbo.dc_nav_drill WHERE source_field = 'transfer_no' AND source_window = 'w_portal' AND dest_window = 'w_transfer_entry_sheet'
ORDER  BY dc_nav_drill_uid;
-- ROLLBACK: DELETE FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND dest_window='w_transfer_entry_sheet'
--           AND source_datawindow IN ('udp_csr_open_order_team','udp_csr_open_bo_req_due_dates_mine','udp_csr_open_bo_req_due_dates');
