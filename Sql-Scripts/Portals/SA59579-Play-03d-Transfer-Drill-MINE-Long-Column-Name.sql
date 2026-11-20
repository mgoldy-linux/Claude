-- SA 59579 - STEP 3d (Play only): Transfer # click-through for MINE - column is named asi_view_oe_line_transfer_transfer_no.
-- Cause found 11/20: a drill row's source_field must equal the DataWindow COLUMN NAME. In csr_open_bo_req_due_dates_mine_v1.srd
-- InfoMaker named the new column asi_view_oe_line_transfer_transfer_no (table_column, the same pattern as oe_hdr_order_no in
-- drill uid 30), not transfer_no, so rows 153/157 (source_field transfer_no) never match.
-- Fix here = add rows for that column name (no .srd change). Alternative = rename the column to transfer_no in InfoMaker
-- (then rows 153/157 already work). Pick ONE name for the Prod .srd and keep it; the original MINE name is covered too.
-- Idempotent. Run on P21Dev.allsurfaces.com / P21Play.
USE P21Play;
GO
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_before, MAX(dc_nav_drill_uid) AS max_before, COUNT(*) AS rows_before FROM dbo.dc_nav_drill;

;WITH wanted(source_datawindow) AS (
    SELECT 'udp_csr_open_bo_req_due_dates_mine_v1' UNION ALL
    SELECT 'udp_csr_open_bo_req_due_dates_mine'
)
INSERT INTO dbo.dc_nav_drill
       (source_window, source_datawindow, source_field, dest_window, dest_datawindow, dest_field,
        row_status_flag, date_created, created_by, date_last_modified, last_maintained_by,
        type_cd, apply_drill_to_all_users, dest_window_name, source_data_field, navigation_type)
SELECT 'w_portal', w.source_datawindow, 'asi_view_oe_line_transfer_transfer_no', 'w_transfer_entry_sheet', 'd_transfer_entry_hdr', 'transfer_no',
       704, GETDATE(), 'mgoldyn', GETDATE(), 'mgoldyn',
       1418, 'Y', 'Transfer Entry', '', 3590
FROM   wanted w
WHERE  NOT EXISTS (SELECT 1 FROM dbo.dc_nav_drill d
                   WHERE d.source_window = 'w_portal' AND d.source_datawindow = w.source_datawindow
                     AND d.source_field = 'asi_view_oe_line_transfer_transfer_no');

SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_after, MAX(dc_nav_drill_uid) AS max_after, COUNT(*) AS rows_after FROM dbo.dc_nav_drill;
SELECT dc_nav_drill_uid, source_datawindow, source_field, dest_window_name, row_status_flag
FROM   dbo.dc_nav_drill WHERE dest_window = 'w_transfer_entry_sheet' AND source_window = 'w_portal'
ORDER  BY dc_nav_drill_uid;
-- ROLLBACK: DELETE FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND source_field='asi_view_oe_line_transfer_transfer_no'
--           AND source_datawindow IN ('udp_csr_open_bo_req_due_dates_mine_v1','udp_csr_open_bo_req_due_dates_mine');