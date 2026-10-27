CREATE VIEW kb_view_customer
AS
----------------------- 
-- Created by Karen Benish
-- June 28, 2016
-- Includes all custom fields on the customer
-- Omits customers that are deleted
-- 08/12/2024: Added flooring_default_location
-- 01/22/2024: Added blakely_cust_id
-- 12/20/2023: Added buying group ILG Interior Logic Group
-- 07/25/2023: Fixed the join for c2 (used for customer class 2 description)
--	Added customer class 3 description
-- 05/11/2023: Added gartman_customer_id field
-- 04/19/2023: Adjusted logic for determing flooring customers, etc. to use kb_table_customer_comclass_salesrep instead of kb_view_cust_comclass_rep 
--	Added installer_ccs_house_rep
-- 07/27/2022: Added Commercial USA buying group
-- 03/04/2022: Changed two subquery joins with IN statements to use varchars for salesrep numbers instead of straight numbers because of implicit conversion
-- 10/30/2020: Adjusted flooring, laminate & ccs customer fields' joins to allow for additional commission classes
-- 03/06/2020: Added BKBG buying group (created 3/2 for Congoleum/Kathy)
-- 05/15/2018: Added the accurate credit limit, credit limit used, and credit status of each account because why does this not
--	Identified all [customer] column names by name for future safing
--	Added website_promos field from customer_ud, Eclipse account number 
-- 06/01/2017: Added central fax number, Dancik account number
-- 03/06/2017: Added identification of which customers are flooring, laminate or CCS
----------------------- 
SELECT 
	-- Address Fields
	[address].corp_address_id
	,[address].id AS cust_id
	,[address].name
	,[address].mail_address1
	,[address].mail_address2
	,[address].mail_address3
	,[address].mail_city
	,[address].mail_state
	,[address].mail_postal_code
	,[address].mail_country
	,[address].phys_address1
	,[address].phys_address2
	,[address].phys_address3
	,[address].phys_city
	,[address].phys_state
	,[address].phys_postal_code
	,[address].phys_country
	,[address].central_phone_number
	,[address].central_fax_number
	,[address].shipping_address
	,[address].carrier_id
	,[address].email_address

	-- Legacy IDs
	,kb_view_dancik_to_p21_acct_crossover.account_number AS dancik_account_number
	,kb_view_dancik_to_p21_acct_crossover.ccs_account_number AS eclipse_account_number
	,customer_ud.gartman_cust_code AS gartman_customer_id
	,customer_ud.blakely_cust_id
	,cust_type.code_description AS customer_type

	-- Customer_ud Fields
	,customer_ud.dba_name
	,CASE ISNULL(customer_ud.opt_out_of_paper_mail, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_paper_mail END AS opt_out_of_paper_mail
	,CASE ISNULL(customer_ud.opt_out_of_faxes, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_faxes END AS opt_out_of_faxes
	,CASE ISNULL(customer_ud.opt_out_of_spiffs, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_spiffs END AS opt_out_of_spiffs
	,CASE ISNULL(customer_ud.woodworking_account, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.woodworking_account END AS woodworking_account
	,CASE ISNULL(customer_ud.employee, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.employee END AS employee
	,CASE ISNULL(customer_ud.closed, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.closed END AS closed
	,CASE ISNULL(customer_ud.opt_out_of_communications, ' ')
		WHEN ' ' THEN 'N' ELSE customer_ud.opt_out_of_communications END AS opt_out_of_communications
	,CASE WHEN flooring_rep.customer_id IS NULL THEN 'N' ELSE 'Y' END AS flooring_customer
	,CASE WHEN laminate_rep.customer_id IS NULL THEN 'N' ELSE 'Y' END AS laminate_customer
	,CASE WHEN ccs_rep.customer_id IS NULL THEN 'N' ELSE 'Y' END AS ccs_customer
	,CASE WHEN installer_rep.customer_id IS NULL THEN 'N' ELSE 'Y' END AS installer_ccs_house_rep
	,ISNULL(customer_ud.ein,'N') AS ein
	,ISNULL(customer_ud.chain,'(None)') AS chain
	,ISNULL(customer_ud.aby,'N') AS aby
	,ISNULL(customer_ud.abb,'N') AS abb
	,ISNULL(customer_ud.alf,'N') AS alf
	,ISNULL(customer_ud.bak,'N') AS bak
	,ISNULL(customer_ud.big,'N') AS big
	,ISNULL(customer_ud.ca1,'N') AS ca1
	,ISNULL(customer_ud.cpl,'N') AS cpl
	,ISNULL(customer_ud.cca,'N') AS cca
	,ISNULL(customer_ud.ct9,'N') AS ct9
	,ISNULL(customer_ud.cna,'N') AS cna
	,ISNULL(customer_ud.fcn,'N') AS fcn
	,ISNULL(customer_ud.fcs,'N') AS fcs --customer_ud.fca removed per Kathy; is a chain instead
	,ISNULL(customer_ud.flc,'N') AS flc
	,ISNULL(customer_ud.fle,'N') AS fle
	,ISNULL(customer_ud.ftg,'N') AS ftg
	,ISNULL(customer_ud.fla,'N') AS fla
	,ISNULL(customer_ud.gco,'N') AS gco
	,ISNULL(customer_ud.gac,'N') AS gac
	,ISNULL(customer_ud.idg,'N') AS idg
	,ISNULL(customer_ud.mix,'N') AS mix
	,ISNULL(customer_ud.miv,'N') AS miv
	,ISNULL(customer_ud.miw,'N') AS miw
	,ISNULL(customer_ud.miu,'N') AS miu
	,ISNULL(customer_ud.nfa,'N') AS nfa
	,ISNULL(customer_ud.pfb,'N') AS pfb
	,ISNULL(customer_ud.pro,'N') AS pro
	,ISNULL(customer_ud.qal,'N') AS qal
	,ISNULL(customer_ud.rgi,'N') AS rgi
	,ISNULL(customer_ud.sha,'N') AS sha
	,ISNULL(customer_ud.sta,'N') AS sta
	,ISNULL(customer_ud.sto,'N') AS sto
	,ISNULL(customer_ud.opr,'N') AS opr
	,ISNULL(customer_ud.tpr,'N') AS tpr
	,ISNULL(customer_ud.thpr,'N') AS thpr
	,ISNULL(customer_ud.tft,'N') AS tft
	,ISNULL(customer_ud.fuse,'N') AS fuse -- aka resource
	,ISNULL(customer_ud.ahs,'N') AS ahs -- was removed but cheryl needs it
	,ISNULL(customer_ud.bkbg,'N') AS bkbg 
	,ISNULL(customer_ud.comu,'N') AS comu
	,ISNULL(customer_ud.ilg,'N') AS ilg
	,customer_ud.website_promos 
	,customer_ud.ccs_default_location
	,customer_ud.flooring_default_location
	,ISNULL(c1.class_description,'(None)') AS customer_class_1
	,ISNULL(c2.class_description,'(None)') AS customer_class_2
	,ISNULL(c3.class_description,'(None)') AS customer_class_3
	,REPLACE(source_type.code_description,' NEW','') AS customer_source_type

	-- Credit Status (has to use the corporate level one sometimes; in those cases, the corp ID will be different from the cust ID or it will be the primary corporate account and the credit limit will be zero)
	,CASE WHEN [address].corp_address_id <> [address].id OR ISNULL([customer].credit_limit,0.0) = 0.0 
		THEN corp_cust.credit_status
		ELSE [customer].credit_status END AS credit_status

	-- Credit Limit (has to use the corporate level one sometimes; in those cases, the corp ID will be different from the cust ID or it will be the primary corporate account and the credit limit will be zero)
	,CASE WHEN [address].corp_address_id <> [address].id OR ISNULL([customer].credit_limit,0.0) = 0.0 
		THEN p21_view_corp_id.credit_limit
		ELSE [customer].credit_limit END AS credit_limit

	-- Credit Limit Used (has to use the corporate level one sometimes; in those cases, the corp ID will be different from the cust ID or it will be the primary corporate account and the credit limit will be zero)
	,CASE WHEN [address].corp_address_id <> [address].id OR ISNULL([customer].credit_limit,0.0) = 0.0 
		THEN p21_view_corp_id.credit_limit
		ELSE [customer].credit_limit END AS credit_limit_used

	-- All of [customer] by field name (with 3 fields renamed)
	,[customer].customer_id
	,[customer].company_id
	,[customer].taxable_flag
	,[customer].resale_certificate
	,[customer].credit_limit AS credit_limit_customer
	,[customer].credit_limit_used AS credit_limit_used_customer
	,[customer].terms_id
	,[customer].salesrep_id
	,[customer].ar_account_no
	,[customer].revenue_account_no
	,[customer].cos_account_no
	,[customer].allowed_account_no
	,[customer].terms_account_no
	,[customer].delete_flag
	,[customer].date_created
	,[customer].date_last_modified
	,[customer].last_maintained_by
	,[customer].customer_id_string
	,[customer].freight_account_no
	,[customer].brokerage_account_no
	,CASE [customer].class_1id WHEN ' ' THEN NULL ELSE [customer].class_1id END AS class_1id
	,CASE [customer].class_2id WHEN ' ' THEN NULL ELSE [customer].class_2id END AS class_2id
	,CASE [customer].class_3id WHEN ' ' THEN NULL ELSE [customer].class_3id END AS class_3id
	,CASE [customer].class_4id WHEN ' ' THEN NULL ELSE [customer].class_4id END AS class_4id
	,CASE [customer].class_5id WHEN ' ' THEN NULL ELSE [customer].class_5id END AS class_5id
	,[customer].trade_percent_disc
	,[customer].accept_partial_orders
	,[customer].acceptable_wait_time
	,[customer].price_file_id
	,[customer].edi_or_paper
	,[customer].security_info
	,[customer].interchg_receiver_id
	,[customer].intl_san
	,[customer].credit_card_no
	,[customer].credit_card_type
	,[customer].credit_card_name
	,[customer].credit_card_expiration_date
	,[customer].last_check_number
	,[customer].last_check_amount
	,[customer].last_check_date
	,[customer].receivable_group_id
	,[customer].credit_limit_per_order
	,[customer].open_item_balance_forward
	,[customer].order_acknowledgments
	,[customer].accept_interchangeable_items
	,[customer].bill_to_contact_id
	,[customer].generate_finance_charges
	,[customer].limit_max_shipments_per_order
	,[customer].credit_limit_check_at_shipment
	,[customer].generate_customer_statements
	,[customer].sic_code
	,[customer].minimum_order_dollar_amount
	,[customer].federal_exemption_number
	,[customer].other_exemption_number
	,[customer].floor_plan_account
	,[customer].default_disposition
	,[customer].fc_percentage
	,[customer].fc_grace_days
	,[customer].minimum_finance_charge
	,[customer].fc_cycle
	,[customer].last_fc_date
	,[customer].statement_frequency_id
	,[customer].highest_credit_limit_used
	,[customer].billed_on_gross_net_qty
	,[customer].state_excise_tax_exemption_no
	,[customer].credit_status AS credit_status_customer
	,[customer].deferred_revenue_account_no
	,[customer].override_revenue_by_item
	,[customer].pick_ticket_type
	,[customer].finance_chg_revenue_account_no
	,[customer].finance_charge_ship_to_id
	,[customer].customer_name
	,[customer].use_consolidated_invoicing
	,[customer].ci_for_complete_orders_only
	,[customer].ci_print_detail
	,[customer].invoice_print_qty
	,[customer].fob_required_flag
	,[customer].cod_required_flag
	,[customer].pricing_method_cd
	,[customer].source_price_cd
	,[customer].multiplier
	,[customer].po_no_required
	,[customer].consolidated_ship_to_id
	,[customer].invoice_batch_uid
	,[customer].customer_statement_history_uid
	,[customer].trading_partner_name
	,[customer].default_rebate_location_id
	,[customer].lot_bill_summary_on_invoices
	,[customer].print_zero_dollar_customers
	,[customer].generate_statements_by
	,[customer].pending_payment_account_no
	,[customer].print_prices_on_packinglist
	,[customer].job_pricing
	,[customer].record_type
	,[customer].record_source
	,[customer].slx_contactid
	,[customer].statement_batch_uid
	,[customer].allow_advance_billing
	,[customer].advance_bill_account_no
	,[customer].include_non_alloc_on_pick_tix
	,[customer].exclude_canceld_from_pick_tix
	,[customer].exclude_hold_from_pick_tix
	,[customer].exclude_canceld_from_pack_list
	,[customer].exclude_hold_from_pack_list
	,[customer].exclude_canceld_from_order_ack
	,[customer].exclude_hold_from_order_ack
	,[customer].disp_addl_info_on_invc_flag
	,[customer].remit_to_address_id
	,[customer].default_branch_id
	,[customer].cust_part_no_group_hdr_uid
	,[customer].currency_id
	,[customer].override_profit_limit
	,[customer].minimum_order_line_profit
	,[customer].maximum_order_line_profit
	,[customer].minimum_order_profit
	,[customer].maximum_order_profit
	,[customer].date_acct_opened
	,[customer].created_by
	,[customer].include_non_alloc_on_pack_list
	,[customer].print_packinglist_in_shipping
	,[customer].source_type_cd
	,[customer].pricing_method_cd_web
	,[customer].source_price_cd_web
	,[customer].multiplier_web
	,[customer].default_orders_to_will_call
	,[customer].send_ucc128info
	,[customer].mfr_no
	,[customer].always_use_job_price
	,[customer].allow_non_job_item
	,[customer].prompt_for_non_job_item
	,[customer].allow_exceed_job_qty
	,[customer].print_lot_attrib_on_invoice
	,[customer].print_lot_attrib_on_packlist
	,[customer].over_tolerance_percentage
	,[customer].under_tolerance_percentage
	,[customer].customer_type_cd
	,[customer].lead_source_id
	,[customer].data_identifier_group_uid
	,[customer].passport_customer_id
	,[customer].cost_center_tracking_option
	,[customer].fascor_wms_pricing_option
	,[customer].allow_item_level_contract_flag
	,[customer].ship_to_credit_limit
	,[customer].legacy_id
	,[customer].parker_customer_cd
	,[customer].web_enabled_flag
	,[customer].allow_line_item_freight_flag
	,[customer].freight_charge_uid
	,[customer].send_dsc856_flag
	,[customer].pass_through_option_flag
	,[customer].enable_budget_codes_flag
	,[customer].enable_aggregate_budgets_flag
	,[customer].max_orders_per_budget
	,[customer].service_terms_id
	,[customer].downpayment_percentage
	,[customer].req_pymt_upon_release_of_items
	,[customer].include_dp_summary_on_invoices
	,[customer].job_number_required_flag
	,[customer].use_last_margin_pricing_flag
	,[customer].invoice_comp_cost_cd_tier1
	,[customer].district_id
	,[customer].preferred_flag
	,[customer].apply_fuel_surcharges_cd
	,[customer].applied_fuelcharges_to_ds_flag
	,[customer].suppress_zero_dollar_flag
	,[customer].invoice_comp_cost_cd_tier2
	,[customer].invoice_comp_cost_cd_tier3
	,[customer].days_until_quote_expires
	,[customer].signature_required_flag
	,[customer].promise_date_buffer
	,[customer].reclaim_discount_on_memos_flag
	,[customer].order_surcharge_uid
	,[customer].split_cores_flag
	,[customer].salesrep_assigned_date
	,[customer].clock_cell_tracking_flag
	,[customer].environmental_fee_flag
	,[customer].admin_fee_flag
	,[customer].epa_cert_on_file_flag
	,[customer].order_disc_type
	,[customer].order_disc_factor
	,[customer].freight_markup_multiplier
	,[customer].floor_plan_taxable_flag
	,[customer].use_vendor_contracts_flag
	,[customer].pedigree_customer
	,[customer].national_account_flag
	,[customer].order_priority_uid
	,[customer].manufacturer_distributor_no
	,[customer].manufacturer_program_type_pct
	,[customer].manufacturer_rebate_loc
	,[customer].use_vendor_item_terms_flag
	,[customer].rental_update_flag
	,[customer].foreign_currency_guarantee_type
	,[customer].sales_market_group_uid
	,[customer].special_labeling_flag
	,[customer].special_packaging_flag
	,[customer].sfdc_account_id
	,[customer].sfdc_create_date
	,[customer].sfdc_update_date
	,[customer].use_sys_ups_handling_chrg_flag
	,[customer].ups_handling_charge
	,[customer].print_pick_fee_flag
	,[customer].zoom360_grade
	,[customer].zoom360_grade_expiration_date
	,[customer].price_label_flag
	,[customer].print_complete_orders_flag
	,[customer].buy_list_hdr_uid
	,[customer].days_overdue_for_credit_hold
	,[customer].gl_code_list_hdr_uid
	,[customer].cmi_customer_note
	,[customer].rma_revenue_account_no
	,[customer].so_po_no_required_flag
	,[customer].ar_batch_type
	,[customer].use_int_address_format_flag
	,[customer].gl_code_override_flag
	,[customer].ucc128_form_filename
	,[customer].lowest_across_libraries_flag
	,[customer].price_rounding_flag
	,[customer].dealer_wrrty_claims_account_no
	,[customer].include_aging_info_on_invoice_flag
	,[customer].decimal_precision_price
	,[customer].private_label_flag
	,[customer].cfn_cost_goods_sold_account
	,[customer].cfn_receivable_account
	,[customer].cfn_revenue_account
	,[customer].servicebench_servicer_no
	,[customer].apply_convenience_fee_flag
	,[customer].default_kit_markup_percent
	,[customer].fiscal_year_start_month
	,[customer].sales_tax_payable_account_no
	,[customer].customer_tax_class
	,[customer].cons_backorders_flag
	,[customer].import_price_tolerance
	,[customer].servicebench_alt_servicer_no
	,[customer].always_use_eft_payment_flag
	,[customer].eft_validation_sent_flag
	,[customer].scheduled_order_discount
	,[customer].will_call_discount
	,[customer].freight_threshold
	,[customer].partner_program_uid
	,[customer].place_orders_on_hold
	,[customer].order_hold_class_id
	,[customer].duplicate_po_no
	,[customer].forms_output_print_flag
	,[customer].forms_output_email_flag
	,[customer].forms_output_fax_flag
	,[customer].customer_consolidation_method
	,[customer].consolidate_per_order
	,[customer].edi846pas_reference_no
	,[customer].purchasing_contact_id
	,[customer].customer_disc_pct
	,[customer].hold_invoice_flag
	,[customer].generate_invoices_by
	,[customer].vendor_id
	,[customer].courtesy_past_due_flag
	,[customer].generic_desc_on_packinglist_flag
	,[customer].generic_desc_on_invoice_ack_flag
	,[customer].fill_or_kill_flag
	,[customer].prevent_dc_switching_flag
	,[customer].bypass_def_item_uom_flag
	,[customer].discount_item_id
	,[customer].individual_invoice_flag
	,[customer].customer_uid
	,[customer].track_customer_package_flag
	,[customer].delivery_charge_inv_mast_uid
	,[customer].mult_cust_part_no_group_flag
	,[customer].marketing_allowance_percentage
	,[customer].ad_allowance_percentage
	,[customer].discount_percentage
	,[customer].discount_gl_account_no
	,[customer].validate_oe_import_pricing_flag
	,[customer].record_usage_actual_loc_flag
	,[customer].stmt_forms_output_print_flag
	,[customer].stmt_forms_output_email_flag
	,[customer].stmt_forms_output_fax_flag
	,[customer].gen_past_due_stmt_flag
	,[customer].pds_forms_output_print_flag
	,[customer].pds_forms_output_email_flag
	,[customer].pds_forms_output_fax_flag
	,[customer].auto_substitute_items_flag
	,[customer].shipping_recalc_price_flag
	,[customer].calculate_canadian_comm_flag
	,[customer].electronic_order_discount_ignore_overdue
	,[customer].use_pallet_labels
	,[customer].consolidated_asn_flag
	,[customer].start_consolidation_date
	,[customer].allow_auto_apply_orig_inv
	,[customer].drum_deposit_flag
	,[customer].multiplier_price_library
	,[customer].complete_lots_flag
	,[customer].weight_per_box
	,corp_cust.customer_name AS corp_address_name

FROM [customer]
LEFT JOIN [address] ON [address].id = [customer].customer_id
LEFT JOIN customer_ud ON [customer].customer_id = customer_ud.customer_id AND [customer].company_id = customer_ud.company_id
LEFT JOIN kb_view_dancik_to_p21_acct_crossover ON [customer].customer_id = kb_view_dancik_to_p21_acct_crossover.customer_id
LEFT JOIN p21_view_codes AS cust_type ON cust_type.code_group_no = 1252 AND cust_type.code_no = [customer].customer_type_cd
LEFT JOIN p21_view_codes AS source_type ON source_type.code_group_no = 1224 AND source_type.code_no = [customer].source_type_cd
LEFT JOIN class AS c1 ON c1.class_id = customer.class_1id AND c1.class_number = 1 AND c1.class_type = 'CS' AND c1.delete_flag = 'N'
LEFT JOIN class AS c2 ON c2.class_id = customer.class_2id AND c2.class_number = 2 AND c2.class_type = 'CS' AND c2.delete_flag = 'N'
LEFT JOIN class AS c3 ON c3.class_id = customer.class_3id AND c3.class_number = 3 AND c3.class_type = 'CS' AND c3.delete_flag = 'N'

-- For identifying Flooring, Laminate and CCS Sales Rep Assignments
--LEFT JOIN (SELECT DISTINCT company_id, customer_id 
--	FROM kb_view_cust_comclass_rep AS ccr
--	LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
--	WHERE ( -- This is overly complicated because unpaid reps and managers are not properly assigned to bags.
--		-- Include logic for all paid salesreps
--		ccr.gets_paid = 'Y' 
--		-- Include logic for flooring based managers (Brad, Erik, John H, Bart, Glenn, House Flooring, Gordon, Bill)
--		OR ccr.salesrep_id IN ('1008','1009','1010','7235','1011','1041','1007','1038')
--		) AND iccu.division = 'Flooring'
--	) AS flooring_rep
--	ON flooring_rep.company_id = [customer].company_id
--	AND flooring_rep.customer_id = [customer].customer_id
LEFT JOIN (SELECT DISTINCT ccr.customer_id 
	FROM kb_table_customer_comclass_salesrep AS ccr
	LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
	WHERE iccu.division = 'Flooring' 
		-- Ignore vendor reps (includes IMC reps and Kevin Isken)
		AND ccr.salesrep_id NOT IN ('1004')
	) AS flooring_rep
	ON flooring_rep.customer_id = [customer].customer_id

--LEFT JOIN (SELECT DISTINCT company_id, customer_id 
--		FROM kb_view_cust_comclass_rep AS ccr
--		LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
--		WHERE ( -- This is overly complicated because unpaid reps and managers are not properly assigned to bags.
--			-- Include logic for all paid salesreps
--			ccr.gets_paid = 'Y' 
--			-- Include logic for laminate based managers (Dave R, Sharon, House Laminate)
--			OR ccr.salesrep_id IN ('1012','6919','1042')
--			) 
--			AND iccu.division = 'Surfacing'
--	) AS laminate_rep
--	ON laminate_rep.company_id = [customer].company_id
--	AND laminate_rep.customer_id = [customer].customer_id
LEFT JOIN (SELECT DISTINCT ccr.customer_id 
	FROM kb_table_customer_comclass_salesrep AS ccr
	LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
	WHERE iccu.division IN ('Board','Surfacing')
		-- Ignore vendor reps (includes IMC reps and Kevin Isken)
		AND ccr.salesrep_id NOT IN ('1004')
	) AS laminate_rep
	ON laminate_rep.customer_id = [customer].customer_id

--LEFT JOIN (SELECT DISTINCT company_id, customer_id 
--		FROM kb_view_cust_comclass_rep AS ccr
--		LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
--		WHERE ccr.gets_paid = 'Y' 
--			AND iccu.division IN ('Pad','Supplies')
--		) AS ccs_rep
--	ON ccs_rep.company_id = [customer].company_id
--	AND ccs_rep.customer_id = [customer].customer_id
LEFT JOIN (SELECT DISTINCT ccr.customer_id 
	FROM kb_table_customer_comclass_salesrep AS ccr
	LEFT JOIN item_commission_class_ud AS iccu ON ccr.commission_class_id = iccu.commission_class_id
	WHERE iccu.division IN ('Pad','Supplies')
		-- Ignore vendor reps (includes IMC reps and Kevin Isken)
		AND ccr.salesrep_id NOT IN ('1004')
	) AS ccs_rep
	ON ccs_rep.customer_id = [customer].customer_id

LEFT JOIN (SELECT DISTINCT ccr.customer_id 
	FROM kb_table_customer_comclass_salesrep AS ccr
	WHERE ccr.salesrep_id = '7913'
	) AS installer_rep
	ON installer_rep.customer_id = [customer].customer_id

-- For credit limit/status
LEFT JOIN [customer] AS corp_cust ON corp_cust.customer_id = [address].corp_address_id
LEFT JOIN p21_view_corp_id ON [address].corp_address_id = p21_view_corp_id.address_id

WHERE [customer].delete_flag = 'N'


