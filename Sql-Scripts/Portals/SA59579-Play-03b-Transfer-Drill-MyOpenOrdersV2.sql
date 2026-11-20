-- SA 59579 - STEP 3b (Play only): click-through for Transfer # on MY OPEN ORDERS V2 (OPEN ORDERS MINE).
-- Same pattern as step 3 (dc_nav_drill row -> Transfer Entry). Idempotent; inert until the .srd has a transfer_no column.
USE P21Play;
GO
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_before, MAX(dc_nav_drill_uid) AS max_before, COUNT(*) AS rows_before FROM dbo.dc_nav_drill;
INSERT INTO dbo.dc_nav_drill
       (source_window, source_datawindow, source_field, dest_window, dest_datawindow, dest_field,
        row_status_flag, date_created, created_by, date_last_modified, last_maintained_by,
        type_cd, apply_drill_to_all_users, dest_window_name, source_data_field, navigation_type)
SELECT 'w_portal', 'udp_my_open_orders_v2', 'transfer_no', 'w_transfer_entry_sheet', 'd_transfer_entry_hdr', 'transfer_no',
       704, GETDATE(), 'mgoldyn', GETDATE(), 'mgoldyn', 1418, 'Y', 'Transfer Entry', '', 3590
WHERE NOT EXISTS (SELECT 1 FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND source_datawindow='udp_my_open_orders_v2' AND source_field='transfer_no');
SELECT IDENT_CURRENT('dbo.dc_nav_drill') AS ident_after, MAX(dc_nav_drill_uid) AS max_after, COUNT(*) AS rows_after FROM dbo.dc_nav_drill;
SELECT dc_nav_drill_uid, source_datawindow, source_field, dest_window_name FROM dbo.dc_nav_drill WHERE source_datawindow='udp_my_open_orders_v2';
-- ROLLBACK: DELETE FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND source_datawindow='udp_my_open_orders_v2' AND source_field='transfer_no';
