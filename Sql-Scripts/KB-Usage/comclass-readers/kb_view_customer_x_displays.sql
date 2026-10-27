CREATE VIEW kb_view_customer_x_displays
AS
SELECT
	kb_table_customer_x_displays.company_id,
	kb_table_customer_x_displays.customer_id,
	kb_view_customer.customer_name,
	kb_view_customer.closed,
	kb_view_customer.credit_status,
	kb_table_displays.display_uid,
	kb_table_displays.display_name,
	kb_table_customer_x_displays.special_edition,
	kb_table_customer_x_displays.date_installed,
	kb_table_customer_x_displays.receive_display_updates AS receive_display_updates_local_display,
	
	--CASE WHEN kb_table_customer_x_displays.customer_id IN 
	--	(SELECT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-NOUPDATE') THEN 'N' 
	--	ELSE 'Y' END 
	CASE WHEN receive_display_updates_customer.customer_id IS NULL THEN 'Y' ELSE 'N' END 
		AS receive_display_updates_customer,

	--CASE WHEN kb_table_customer_x_displays.customer_id IN 
	--	(SELECT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-UPDATES0') THEN 'Y' 
	--	ELSE 'N' END 
	CASE WHEN updates_free_customer.customer_id IS NOT NULL THEN 'Y' ELSE 'N' END 
		AS updates_free_customer,


	--CASE WHEN kb_table_customer_x_displays.customer_id IN 
	--	(SELECT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-UPDATESAPPROVAL') THEN 'Y' 
	--	ELSE 'N' END 
	CASE WHEN updates_need_approval_customer.customer_id IS NOT NULL THEN 'Y' ELSE 'N' END
		AS updates_need_approval_customer,
	
	kb_table_customer_x_displays.notes AS notes_for_local_display,
	kb_table_customer_x_displays.date_last_update AS date_last_update_local_display,
	kb_table_customer_x_displays.update_priority,
	kb_table_displays.display_item_uid,
	p21_view_inv_mast.item_id AS display_item_id,
	kb_table_displays.product_group_id,
	kb_table_displays.manufacturer_id,
	kb_table_displays.dimensions_l,
	kb_table_displays.dimensions_w,
	kb_table_displays.dimensions_h,
	CAST(CAST(kb_table_displays.dimensions_l AS FLOAT) AS VARCHAR(12)) + '" x ' + CAST(CAST(kb_table_displays.dimensions_w AS FLOAT) AS VARCHAR(12)) + '" x ' +
		CAST(CAST(kb_table_displays.dimensions_h AS FLOAT) AS VARCHAR(12)) + '"' AS dimensions,
	kb_table_displays.for_sale AS display_is_for_sale,
	kb_table_displays.sampled AS display_is_sampled,
	kb_table_displays.image_url,
	kb_table_displays.notes AS notes_overall_display,
	kb_table_displays.sfdc_id,
	--dbo.kb_fn_get_salesrep('1', kb_table_customer_x_displays.customer_id, icc.commission_class_id) 
	cccs.salesrep_id AS salesrep_id,
	kb_view_salesrep.salesrep_name,

	kb_table_customer_x_displays.customer_x_display_uid,
	kb_table_displays.sales_discount_group_id,
	kb_table_customer_x_displays.serial_no,
	cust_type.code_description AS customer_type,
	--dbo.kb_fn_get_sales_manager_value(
	--	--dbo.kb_fn_get_salesrep('1', CONVERT(DECIMAL(19,0),kb_table_customer_x_displays.customer_id), icc.commission_class_id),
	--	kb_view_salesrep.salesrep_id,
	--	NULL, 
	--	icc.commission_class_id) 
	cccs.sales_manager_value
		AS sales_manager_value,
	dbo.kb_fn_get_sales_manager_names(NULL, NULL, cccs.sales_manager_value) AS sales_manager_name,
	icc.commission_class_id

FROM kb_table_customer_x_displays

INNER JOIN kb_table_displays 
	ON kb_table_displays.display_uid = kb_table_customer_x_displays.display_uid
	AND kb_table_displays.row_status_flag = 704

INNER JOIN kb_view_customer
	ON kb_table_customer_x_displays.customer_id = kb_view_customer.customer_id

LEFT JOIN p21_view_codes AS cust_type ON cust_type.code_group_no = 1252 AND cust_type.code_no = kb_view_customer.customer_type_cd
LEFT JOIN p21_view_inv_mast	
	ON p21_view_inv_mast.inv_mast_uid = kb_table_displays.display_item_uid
LEFT JOIN item_commission_class AS icc 
	ON icc.commission_class_id = dbo.kb_fn_comclass_convert(COALESCE(commission_class_override, p21_view_inv_mast.commission_class_id))

LEFT JOIN (SELECT DISTINCT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-NOUPDATE') AS receive_display_updates_customer
	ON receive_display_updates_customer.customer_id = kb_table_customer_x_displays.customer_id
LEFT JOIN (SELECT DISTINCT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-UPDATES0') AS updates_free_customer
	ON updates_free_customer.customer_id = kb_table_customer_x_displays.customer_id
LEFT JOIN (SELECT DISTINCT customer_id FROM kb_view_customer_x_dealer_type WHERE dealer_type_id = 'SAM-UPDATESAPPROVAL') AS updates_need_approval_customer
	ON updates_need_approval_customer.customer_id = kb_table_customer_x_displays.customer_id

LEFT JOIN kb_table_customer_comclass_salesrep AS cccs 
	ON cccs.customer_id = kb_table_customer_x_displays.customer_id
	AND cccs.commission_class_id = icc.commission_class_id

LEFT JOIN kb_view_salesrep 
	ON kb_view_salesrep.salesrep_id = cccs.salesrep_id


WHERE kb_table_customer_x_displays.row_status_flag = 704

