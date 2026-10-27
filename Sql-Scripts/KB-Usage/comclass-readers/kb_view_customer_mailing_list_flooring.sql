CREATE VIEW kb_view_customer_mailing_list_flooring
AS
SELECT 
	-- Customer & salesrep info
	[customer].customer_id
	,customer_ud.dba_name
	,[customer].customer_name

	,STUFF( ( SELECT ', ' + combo.salesrep_name
			FROM (SELECT DISTINCT rep.salesrep_name
				FROM kb_table_customer_comclass_salesrep AS cccs2
				INNER JOIN item_commission_class_ud AS iccu2 
					ON cccs2.commission_class_id = iccu2.commission_class_id
					AND iccu2.division = 'Flooring'
				INNER JOIN kb_view_salesrep AS rep 
					ON cccs2.salesrep_id = rep.salesrep_id_varchar
				WHERE cccs2.customer_id = [customer].customer_id) AS combo
			FOR XML PATH(''),TYPE
		).value('.','VARCHAR(MAX)')
	,1,2,'') AS flooring_salesrep_name

	/*
	,CASE bag1_rep.salesrep_id
		WHEN bag2_rep.salesrep_id THEN CAST(bag1_rep.salesrep_id AS VARCHAR(16))
		ELSE CAST(ISNULL(bag1_rep.salesrep_id,'') AS VARCHAR(16)) + ', ' + CAST(ISNULL(bag2_rep.salesrep_id,'') AS VARCHAR(16))
	END AS flooring_salesrep_id
	,CASE bag1_rep.salesrep_id
		WHEN bag2_rep.salesrep_id THEN bag1_rep.salesrep_name
		ELSE bag1_rep.salesrep_name + ', ' + bag2_rep.salesrep_name
	END AS flooring_salesrep_name
	,CASE ISNULL(bag1_rep.sales_manager_id,'')
		WHEN ISNULL(bag2_rep.sales_manager_id,'') THEN CAST(bag1_rep.sales_manager_id AS VARCHAR(16))
		ELSE CAST(ISNULL(bag1_rep.sales_manager_id,'') AS VARCHAR(16)) + ', ' + CAST(ISNULL(bag2_rep.sales_manager_id,'') AS VARCHAR(16))
	END AS flooring_sales_manager_id
	,CASE ISNULL(bag1_rep.sales_manager_id,'')
		WHEN ISNULL(bag2_rep.sales_manager_id,'') THEN bag1_rep.sales_manager_name
		ELSE bag1_rep.sales_manager_name + ', ' + bag2_rep.sales_manager_name
	END AS flooring_sales_manager_name
	,dbo.kb_fn_get_salesrep(1,[customer].customer_id,'BOARD') AS board_salesrep_id
	,dbo.kb_fn_get_salesrep(1,[customer].customer_id,'LAMINATE') AS laminate_salesrep_id
	,dbo.kb_fn_get_salesrep(1,[customer].customer_id,'PADDING') AS padding_salesrep_id
	,dbo.kb_fn_get_salesrep(1,[customer].customer_id,'SUPPLIES') AS supplies_salesrep_id
	*/
	,[customer].class_2id
	-- Mailing address
	,[address].mail_address1
	,[address].mail_address2
	,[address].mail_address3
	,[address].mail_city
	,[address].mail_state
	,[address].mail_postal_code
	,[address].mail_country
	-- Physical address
	,[address].phys_address1
	,[address].phys_address2
	,[address].phys_address3
	,[address].phys_city
	,[address].phys_state
	,[address].phys_postal_code
	,[address].phys_country
	,[address].central_phone_number
	-- Corporate address ID & email
	,[address].corp_address_id
	,[address].shipping_address
	,[address].email_address
	-- Mailing & marketing flags
	,CASE customer_ud.opt_out_of_paper_mail
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_paper_mail END AS opt_out_of_paper_mail
	,CASE customer_ud.opt_out_of_faxes
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_faxes END AS opt_out_of_faxes
	,CASE customer_ud.opt_out_of_spiffs
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_spiffs END AS opt_out_of_spiffs
	,CASE customer_ud.woodworking_account
		WHEN ' ' THEN 'N' ELSE customer_ud.woodworking_account END AS woodworking_account
	,CASE customer_ud.employee
		WHEN ' ' THEN 'N' ELSE customer_ud.employee END AS employee
	,CASE customer_ud.closed
		WHEN ' ' THEN 'N' ELSE customer_ud.closed END AS closed
	,customer_ud.chain
	-- Buying groups and whatnot
	,customer_ud.aby
	,customer_ud.abb
	,customer_ud.alf
	,customer_ud.bak
	,customer_ud.big
	,customer_ud.ca1
	,customer_ud.cpl
	,customer_ud.cca
	,customer_ud.ct9
	,customer_ud.cna
	,customer_ud.fcn
	,customer_ud.fca
	,customer_ud.flc
	,customer_ud.fle
	,customer_ud.ftg
	,customer_ud.fla
	,customer_ud.gco
	,customer_ud.gac
	,customer_ud.idg
	,customer_ud.mix
	,customer_ud.miv
	,customer_ud.miw
	,customer_ud.miu
	,customer_ud.nfa
	,customer_ud.pfb
	,customer_ud.pro
	,customer_ud.qal
	,customer_ud.rgi
	,customer_ud.sha
	,customer_ud.sta
	,customer_ud.sto
	,customer_ud.opr
	,customer_ud.tpr
	,customer_ud.thpr
	,customer_ud.tft
	
FROM [customer]
INNER JOIN [address]
	ON [address].id = [customer].customer_id
LEFT JOIN customer_ud 
	ON [customer].customer_id = customer_ud.customer_id
	AND [customer].company_id = customer_ud.company_id

-- Only include customers with a flooring sales rep
INNER JOIN (
	SELECT DISTINCT cccs.customer_id 
	FROM kb_table_customer_comclass_salesrep AS cccs
	INNER JOIN item_commission_class_ud AS iccu
		ON iccu.commission_class_id = cccs.commission_class_id
		AND iccu.division = 'Flooring'
	) AS flooring_cust 
	ON flooring_cust.customer_id = [customer].customer_id


--LEFT JOIN kb_view_salesrep_assignments AS bag1_rep
--	ON bag1_rep.customer_id = [customer].customer_id
--	AND bag1_rep.commission_class_id = 'BAG1'
--LEFT JOIN kb_view_salesrep_assignments AS bag2_rep
--	ON bag2_rep.customer_id = [customer].customer_id
--	AND bag2_rep.commission_class_id = 'BAG2'

WHERE [customer].delete_flag = 'N'
	--AND (bag1_rep.salesrep_id IS NOT NULL OR bag2_rep.salesrep_id IS NOT NULL)
	AND [customer].customer_type_cd = 1203 -- Omit prospects
	AND ISNULL(customer_ud.opt_out_of_communications, ' ') <> 'Y'

