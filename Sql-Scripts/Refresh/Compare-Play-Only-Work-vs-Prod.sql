-- READ-ONLY. Run in SSMS against P21.allsurfaces.com (Prod), database P21.
-- Takes the Play-side findings from Inventory-P21Play-Only-Work.sql (10/28) and shows which exist in Prod.
--   MISSING IN PROD  = Play-only: script it out before the restore or it is lost.
--   PROD OLDER       = Prod has it but Play has a newer version: Play edit would be lost.
--   in Prod          = survives IF the deploy was before the backup being restored was taken.
USE [P21];
SET NOCOUNT ON;

-- 1. Objects (Play modify_date embedded)
SELECT v.name, v.play_modify,
       CASE WHEN o.object_id IS NULL THEN 'MISSING IN PROD'
            WHEN o.modify_date < v.play_modify THEN 'PROD OLDER' ELSE 'in Prod' END AS status,
       o.modify_date AS prod_modify
FROM (VALUES
 ('asi_proc_sales_rep_export','2026-10-21 15:50'),('asi_fnt_customer_period_sales','2026-10-19 14:49'),
 ('asi_fnt_invoice_price_cost','2026-10-19 14:26'),('asi_fnt_invoice_line_rewards','2026-10-19 14:26'),
 ('asi_view_salesrep_division_manager','2026-10-16 12:27'),('asi_fn_purchasing_open_bo_age','2026-10-15 09:56'),
 ('asi_proc_cancel_expired_quotes','2026-10-12 09:13'),('asi_expired_quote_cancel_log','2026-10-12 09:13'),
 ('p21_view_alert_oe_OrderEntry','2026-10-07 08:34'),('asi_proc_users_ud_salesrep_baseline_refresh','2026-10-05 12:20'),
 ('asi_view_users_ud_salesrep_changes','2026-10-05 12:20'),('asi_users_ud_salesrep_baseline','2026-10-05 12:20'),
 ('asi_proc_customer_pricing_loc_items','2026-09-29 11:55'),('asi_view_customer_open_order_lines','2026-09-25 08:27'),
 ('kb_table_displays','2026-09-24 16:26'),('ds_view_transfers','2026-09-22 11:25'),('v_transfer_portal_status','2026-09-22 10:46'),
 ('asi_fnt_sa55014_sales_invoiced_yesterday','2026-09-16 14:06'),('asi_email_context_flag','2026-09-15 17:07'),
 ('asi_view_vendor_invoice_edi_charges','2026-09-15 07:10'),('asi_proc_copy_p21_user','2026-09-13 09:56'),
 ('asi_cancel_open_orders_by_user','2026-09-09 17:19'),('asi_cancel_order','2026-09-09 17:18'),
 ('p21_view_vendor_invoice_report','2026-08-12 10:23'),('lost_sales_transaction','2026-08-06 15:08'),
 ('asi_proc_po_required_date','2026-08-06 11:24'),('asi_table_po_line_required_date_frozen','2026-08-06 11:24'),
 ('asi_table_po_header_required_date_frozen','2026-08-06 11:24'),('asi_fn_po_next_business_day','2026-08-06 11:24'),
 ('asi_proc_compare_p21_users','2026-08-06 07:53')
) v(name, play_modify)
LEFT JOIN sys.objects o ON o.name = v.name AND o.is_ms_shipped = 0
ORDER BY status DESC, v.name;

-- 2. Business rules
SELECT v.rule_name, CASE WHEN b.business_rule_uid IS NULL THEN 'MISSING IN PROD' ELSE 'in Prod' END AS status, b.date_last_modified AS prod_modify
FROM (VALUES ('asi_email_context_flag'),('asi_oe_order_ack_email_subject'),('_Update_Override_Name'),
             ('asi_oe_email_close_diag'),('asi_po_required_date')) v(rule_name)
LEFT JOIN dbo.business_rule b ON b.rule_name = v.rule_name;

-- 3. Alert implementations (by name)
SELECT v.n AS alert_implementation_name, CASE WHEN a.alert_implementation_uid IS NULL THEN 'MISSING IN PROD' ELSE 'in Prod' END AS status,
       a.alert_implementation_uid, a.row_status_flag, a.date_last_modified AS prod_modify
FROM (VALUES ('Low Margin Alert - Pricing Review (Std > Supplier)'),('Low Margin Alert - Team'),('Test Verify Alerts'),
             ('Low PAD Margin Alert - Purchasing Escalation (MAC)'),('Low PAD Margin Alert - Team'),
             ('Low Margin Alert - Purchasing Escalation (MAC)'),('ZZTEST Stale Cache Check')) v(n)
LEFT JOIN dbo.alert_implementation a ON a.alert_implementation_name = v.n;

-- 4. Portals created in Play after 8/3 (by datawindow_name)
SELECT v.n AS datawindow_name, CASE WHEN p.portal_user_defined_uid IS NULL THEN 'MISSING IN PROD' ELSE 'in Prod' END AS status, p.date_last_modified AS prod_modify
FROM (VALUES ('br_will_call_orders'),('br_sal_sales_invoiced_yesterday_v2'),('purchasing_open_bo_age_v1'),
 ('purchasing_open_backorders_nonsamples_mine_v4'),('asi_orders_by_cust_item_date'),('invoice_tab_price_cost_detail_v1'),
 ('br_open_po_v3'),('purchasing_open_po_management_samples_v1'),('purchasing_open_po_management_v1'),
 ('purchasing_open_backorders_nonsamples_v1'),('purchasing_open_backorders_nonsamples_mine_v5'),
 ('purchasing_open_po_management_v2'),('purch_open_po_edi_ack_exceptions_v5'),('br_open_po_wo_directs_all_v1')) v(n)
LEFT JOIN dbo.portal_user_defined p ON p.datawindow_name = v.n;

-- 5. Prod's last backup finish (what tomorrow's restore will contain, if it is the source)
SELECT TOP (3) database_name, backup_start_date, backup_finish_date, type
FROM msdb.dbo.backupset WHERE database_name = 'P21' AND type = 'D' ORDER BY backup_finish_date DESC;
