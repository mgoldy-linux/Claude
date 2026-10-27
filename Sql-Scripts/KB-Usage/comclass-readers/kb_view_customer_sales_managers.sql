CREATE VIEW kb_view_customer_sales_managers
AS
	-----------------------------------------
	-- This version, while fast, failed because one salesrep will have sales managers for each comclass, regardless of the comclass that they are actually being used for on that customer
	-- so if Brian is the flooring rep and Steve is the supplies rep, and Brian's flooring manager is Brad but Steve's flooring manager is Gordon, both Gordon and Brad would see that customer, 
	-- which is confusing and wrong.
	-----------------------------------------
	--WITH mgr_f AS (
	--	SELECT c.customer_id, flooring_mgr.salesrep_id, flooring_mgr.salesrep_id_varchar,  'BAG1' AS [commission_class_id]
	--	FROM customer_salesrep AS cs
	--	INNER JOIN kb_view_customer AS c ON cs.customer_id = c.customer_id
	--	INNER JOIN contacts_ud AS salesrep_ud ON cs.salesrep_id = salesrep_ud.id
	--	OUTER APPLY dbo.kb_fnt_sales_manager_expand_table(salesrep_ud.sales_manager_value_flooring) AS flooring_mgr
	--	WHERE c.delete_flag = 'N' AND cs.row_status_flag = 704
	--), mgr_l AS (
	--	SELECT c.customer_id, laminate_mgr.salesrep_id , laminate_mgr.salesrep_id_varchar, 'LAMINATE' AS [commission_class_id]
	--	FROM customer_salesrep AS cs
	--	INNER JOIN kb_view_customer AS c ON cs.customer_id = c.customer_id
	--	INNER JOIN contacts_ud AS salesrep_ud ON cs.salesrep_id = salesrep_ud.id
	--	OUTER APPLY dbo.kb_fnt_sales_manager_expand_table(salesrep_ud.sales_manager_value_laminate) AS laminate_mgr
	--	WHERE c.delete_flag = 'N' AND cs.row_status_flag = 704
	--), mgr_b AS (
	--	SELECT c.customer_id, board_mgr.salesrep_id , board_mgr.salesrep_id_varchar, 'BOARD' AS [commission_class_id]
	--	FROM customer_salesrep AS cs
	--	INNER JOIN kb_view_customer AS c ON cs.customer_id = c.customer_id
	--	INNER JOIN contacts_ud AS salesrep_ud ON cs.salesrep_id = salesrep_ud.id
	--	OUTER APPLY dbo.kb_fnt_sales_manager_expand_table(salesrep_ud.sales_manager_value_board) AS board_mgr
	--	WHERE c.delete_flag = 'N' AND cs.row_status_flag = 704
	--), mgr_p AS (
	--	SELECT c.customer_id, pad_mgr.salesrep_id , pad_mgr.salesrep_id_varchar, 'PADDING' AS [commission_class_id]
	--	FROM customer_salesrep AS cs
	--	INNER JOIN kb_view_customer AS c ON cs.customer_id = c.customer_id
	--	INNER JOIN contacts_ud AS salesrep_ud ON cs.salesrep_id = salesrep_ud.id
	--	OUTER APPLY dbo.kb_fnt_sales_manager_expand_table(salesrep_ud.sales_manager_value_pad) AS pad_mgr
	--	WHERE c.delete_flag = 'N' AND cs.row_status_flag = 704
	--), mgr_s AS (
	--	SELECT c.customer_id, supplies_mgr.salesrep_id , supplies_mgr.salesrep_id_varchar, 'SUPPLIES' AS [commission_class_id]
	--	FROM customer_salesrep AS cs
	--	INNER JOIN kb_view_customer AS c ON cs.customer_id = c.customer_id
	--	INNER JOIN contacts_ud AS salesrep_ud ON cs.salesrep_id = salesrep_ud.id
	--	OUTER APPLY dbo.kb_fnt_sales_manager_expand_table(salesrep_ud.sales_manager_value_supplies) AS supplies_mgr
	--	WHERE c.delete_flag = 'N' AND cs.row_status_flag = 704
	--)

	--SELECT customer_id, salesrep_id AS sales_manager_id, salesrep_id_varchar AS sales_manager_id_varchar, commission_class_id
	--FROM (select * from mgr_f union select * from mgr_l union select * from mgr_b union select * from mgr_p union select * from mgr_s) mgrs
	

	SELECT ccs.*, smva.salesrep_id AS sales_manager_id,
		smva.salesrep_id_varchar AS sales_manager_id_varchar

	FROM kb_table_customer_comclass_salesrep AS ccs
	LEFT JOIN kb_table_sales_manager_values_all AS smva ON ccs.sales_manager_value = smva.sales_manager_value
	


