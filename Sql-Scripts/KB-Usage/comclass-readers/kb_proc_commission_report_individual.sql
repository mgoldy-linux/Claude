CREATE PROC kb_proc_commission_report_individual (
	@commission_start_date AS DATETIME 
	,@commission_end_date AS DATETIME
	,@salesrep_id INTEGER = NULL
	,@sales_manager_id INTEGER = NULL
	,@branch_id DECIMAL(19,0) = NULL
	,@regional_branch_manager_id VARCHAR(50) = NULL
	,@other_manager_id VARCHAR(50) = NULL
)
AS
BEGIN
	----------------------- 
	-- Created by Karen Benish
	-- June 20, 2023
	-- Procedure that calculates commission using the P21 commission rules and special exceptions for 
	--	individual sales reps, sales managers, branch managers, regional managers or other managers (product managers?)
	-- 03/22/2024: Changed to use kb_fn_get_comm_rule_payout_rate_description 
	----------------------- 
	SET NOCOUNT ON
	
	-- PROCEDURE TO DO LIST:
	--X	Make this work for CCS Sales Rep
	--X Add the commission exceptions where a CCS sales rep gets paid out as a duplicate
	--X Make this work for AT Sales Rep
	--X	Run a salesrep ID equivalent for Sales Managers too
	--X	Make this work for AT Sales Manager
	--X	Create temp table to store results; convert Select statements to Insert statements 
	--X	Make this work for CCS Sales Manager 
	--X	Make this work for CCS Branch Manager
	--X	Add the commission exceptions where that branch manager gets paid out as a duplicate
	--X	Make this work for CCS Regional Branch Managers
	--X	Make this work for Carpet Weavers' EDI orders going to Springfield & Hammond exception 
	--	Make this work for exceptions by order number (like Pete Breunig, Rigo Zamudio)
		--X Add an override sales rep ID field on the order header for jobs like that
		--X	Add existing override data to that field
		--X	Adjust the calculation logic to follow that override first
		-- Test run where the override is for the rep you're running it for
		-- Test run where the override is taking commission from the rep you're running it for
	--	Make this work for Steve Rosenthal
	--	Make this work for Tony Basic
	--	Protect against commission_rule_detail cartesian (multiple calculation rows)
	--	(optional) Make this work for CCS Regional Ops Managers (not available yet as there's no commission formula)
	--	(optional) Make this work for ATCCS Product Managers (not available yet as there's no commission formula)
	
	/**************************
		Data Validation & Testing
	***************************/

	-- TO DO LIST:
	--X	Make sure the dates are valid
	--X		Aren't too far apart (max 2 months?)
	--X		Aren't in the future
	--X	Make sure the salesrep ID or sales manager ID is valid
	--X		Exists in kb_view_salesrep
	--X		Has a commission schedule/rule scenario
	--X	Make sure the branch ID is valid
	--X		Exists in kb_table_ccs_locations
	--X		Has a commission schedule/rule scenario
	--

		--declare @commission_start_date DATETIME = '05-22-2023'
		--declare @commission_end_date DATETIME = '05-22-2023 23:59:59.997'
		--declare @salesrep_id INTEGER = NULL
		--declare @sales_manager_id INTEGER = 1047

	
	/**************************
	Intentional Exceptions Used in this Procedure
	***************************
		- All Tile sales reps get a commission of 2% of sales dollars when selling products with a negative GP%
		- Duplicate Payouts
			- CCS Rep # 8826 Mark Ames gets Supplies at 1% of Sales for corp # 1101068 Carpet Decorators
			- CCS Rep # 1058 Jerry Ewing gets Supplies at 1% of Sales for corp # 3000610 America's Floor Source
			- CCS Rep # 1065 Andy Thuston gets Supplies at 1% of Sales for corp # 1050988 Carpet Tech
			- CCS Branch # 121 Rep # 1084 Joe Chervenka gets Padding & Supplies at 1% of Sales for cust # 1034309 Carpet City Eau Claire (only if it's not his location already)
			- ATCCS Sales Managers may be assigned many-to-one on a given sales rep / customer / commission class sale
		- Sales managers' commission rates, if available, are set in this procedure.  This is for two reasons:
			- to allow for different rates as a sales rep than as a manager 
			- to allow for flexibility for manager commission structures, as that is not yet well defined
	***************************/



	DECLARE @error_explanation VARCHAR(250) = NULL
	BEGIN /************* Date validation *************/
		IF (@commission_start_date > GetDate())
			SET @error_explanation = 'Commission start date of ' + FORMAT(@commission_start_date,'yyyy-MM-dd hh:mm:ss tt') + ' is invalid because it is in the future.'
		ELSE IF (@commission_start_date > @commission_end_date)
			SET @error_explanation = 'Commission start date of ' + FORMAT(@commission_start_date,'yyyy-MM-dd hh:mm:ss tt') + ' is invalid because it is after the end date of ' + FORMAT(@commission_end_date,'yyyy-MM-dd hh:mm:ss tt') + '.'
		ELSE IF (@commission_end_date > GetDate())
			SET @error_explanation = 'Commission end date of ' + FORMAT(@commission_end_date,'yyyy-MM-dd hh:mm:ss tt') + ' is invalid because it is in the future.'
		ELSE IF (DateDiff(Day, @commission_start_date, @commission_end_date) > 65)
			SET @error_explanation = 'Commission start date of ' + FORMAT(@commission_start_date,'yyyy-MM-dd hh:mm:ss tt') + ' and end date of ' + FORMAT(@commission_end_date,'yyyy-MM-dd hh:mm:ss tt') + ' are invalid because they span more than two months.'

		IF (@error_explanation IS NOT NULL)
		BEGIN
			RAISERROR(@error_explanation, 12, 1)
			RETURN
		END
	END 
	BEGIN /************* Input combination validation *************/
		IF (@salesrep_id IS NOT NULL
			AND (ISNULL(@sales_manager_id, @salesrep_id) <> @salesrep_id))
			SET @error_explanation = 'Sales rep ID ' + CONVERT(VARCHAR(16), @salesrep_id) + ' does not match sales manager ID ' + CONVERT(VARCHAR(16), @sales_manager_id) + ', and this procedure can only be run for a single ID at a time.'
		ELSE IF ((@salesrep_id IS NOT NULL OR @sales_manager_id IS NOT NULL)
			AND (@branch_id IS NOT NULL OR @regional_branch_manager_id IS NOT NULL 
				OR @other_manager_id IS NOT NULL))
			SET @error_explanation = 'Sales rep/manager commission cannot be calculated at the same time as other commissions (branch, other manager, etc.).' 
		ELSE IF ((@branch_id IS NOT NULL OR @regional_branch_manager_id IS NOT NULL 
			)
			AND (@other_manager_id IS NOT NULL))
			SET @error_explanation = 'Branch/regional manager commission cannot be calculated at the same time as other manager commissions).' 

		IF (@error_explanation IS NOT NULL)
		BEGIN
			RAISERROR(@error_explanation, 12, 1)
			RETURN
		END
	END
	
	-- Make a cached version of kb_view_cust_comclass_rep
	-- to determine how much each rep gets paid for every combination of these customers & commission classes
	CREATE TABLE #ccr (company_id VARCHAR(8), commission_class_id VARCHAR(8), customer_id DECIMAL(19,0), salesrep_id INT, 
		commission_rule_id VARCHAR(8), gets_paid VARCHAR(1), comm_family VARCHAR(255), mgr_user_id VARCHAR(40), mgr_sales_where_clause_description VARCHAR(500))
	CREATE CLUSTERED INDEX cx_ccr ON #ccr (company_id, customer_id, commission_class_id, salesrep_id, gets_paid, comm_family);

	CREATE TABLE #comm_results (
		invoice_line_uid INT
		,commission_type VARCHAR(40)
		,commissioned_id INT
		,commissioned_person VARCHAR(40)
		,salesrep_id INT
		,salesrep_name VARCHAR(40)
		,sales_manager_id VARCHAR(16)
		,sales_manager_name VARCHAR(50)
		,sales_location_id DECIMAL(19,0)
		,customer_id DECIMAL(19,0)
		,customer_name VARCHAR(255)
		,invoice_date DATETIME
		,invoice_no VARCHAR(10)
		,line_no DECIMAL(19,0)
		,order_no VARCHAR(8)
		,job_name VARCHAR(40)
		,manufacturer_name VARCHAR(255)
		,item_id VARCHAR(40)
		,commission_class_id VARCHAR(8)
		,product_group_desc VARCHAR(40)
		,qty_shipped DECIMAL(19,9)
		,base_unit VARCHAR(8)
		,sales_price_home DECIMAL(19,9)
		,line_other_cost_home DECIMAL(19,9)
		,gross_profit_dollars DECIMAL(19,9)
		,gp_pct DECIMAL(19,9)
		,rma_flag CHAR(1)
		,linked_to_rma CHAR(1)
		,rebilled_flag CHAR(1)
		,comm_family VARCHAR(20)
		,commission_rule_id VARCHAR(8)
		,rule_commission_logic VARCHAR(65)
		,rule_commission_value DECIMAL(19,9)
		,special_commission VARCHAR(255)
		,adjusted_commission_value DECIMAL(19,9)
		)
	CREATE CLUSTERED INDEX idx_comm_results ON #comm_results (customer_id, salesrep_id, commission_class_id, sales_manager_id)
	CREATE INDEX idx_comm_results_2 ON #comm_results (invoice_line_uid)

	IF (@salesrep_id IS NOT NULL 
		OR @sales_manager_id IS NOT NULL) 
	BEGIN /************* Sales Manager and Sales Rep Runs *************/
		
		SET @salesrep_id = ISNULL(@salesrep_id, @sales_manager_id) -- because a sales manager can have sales as a sales rep too
		DECLARE @salesrep_id_varchar VARCHAR(16) = CONVERT(VARCHAR(16), @salesrep_id)
	
		-- Sales rep / Sales Mgr validation
		IF (@sales_manager_id IS NULL -- This is a salesrep run
			AND (SELECT COUNT(*) FROM customer_salesrep WHERE row_status_flag = 704 AND salesrep_id = @salesrep_id_varchar) = 0)
			SET @error_explanation = 'Salesrep ID of ' + @salesrep_id_varchar + ' is invalid because it is not assigned to any customers.'
		ELSE IF (@sales_manager_id IS NOT NULL -- This is a sales manager run
			AND (SELECT COUNT(*) FROM kb_table_sales_manager_values WHERE salesrep_id = @sales_manager_id) = 0 )
			SET @error_explanation = 'Sales Manager ID of ' + @salesrep_id_varchar + ' is invalid.'
		ELSE IF (@sales_manager_id IS NULL -- This is a sales manager run
			AND (SELECT COUNT(*) FROM kb_view_salesrep WHERE salesrep_id = @salesrep_id) = 0)
			SET @error_explanation = 'Salesrep ID of ' + @salesrep_id_varchar + ' is invalid because it is not present on kb_view_salesrep.'
		ELSE IF (@sales_manager_id IS NOT NULL -- This is a sales manager run
			AND (SELECT COUNT(*) FROM kb_view_salesrep WHERE salesrep_id = @sales_manager_id) = 0)
			SET @error_explanation = 'Sales Manager ID of ' + @salesrep_id_varchar + ' is invalid because it is not present on kb_view_salesrep.'
		ELSE IF (@sales_manager_id IS NULL -- This is a salesrep run
			AND ((SELECT COUNT(*) FROM salesrep_commission WHERE salesrep_id = @salesrep_id_varchar AND delete_flag = 'N') = 0))
			SET @error_explanation = 'Salesrep ID of ' + @salesrep_id_varchar + ' is invalid because it does not have a commission schedule assigned to it.'

		IF (@error_explanation IS NOT NULL)
		BEGIN
			RAISERROR(@error_explanation, 12, 1)
			RETURN
		END

		
		-- Insert sales first, calculations second (for performance)
		INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, order_no, job_name  --comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value 
			)
		-- Salesrep Commission (normal)
		( 
		SELECT 
			shrv.invoice_line_uid
			,'Salesrep' AS commission_type
			,NULL AS commissioned_id
			,NULL AS commissioned_person
			,shrv.salesrep_id
			,shrv.salesrep_name
			,shrv.manager_id AS sales_manager_id
			,shrv.manager_name AS sales_manager_name
			,shrv.sales_location_id
			,shrv.customer_id
			,shrv.customer_name
			,shrv.invoice_date
			,shrv.invoice_no
			,shrv.line_no
			,shrv.manufacturer_name
			,shrv.item_id
			,shrv.commission_class_id
			,shrv.product_group_desc
			,shrv.qty_shipped
			,shrv.base_unit
			,shrv.sales_price_home
			,shrv.line_other_cost_home
			,shrv.gross_profit_dollars
			,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
			,shrv.rma_flag
			,shrv.linked_to_rma
			,shrv.rebilled_flag
			,shrv.order_no
			,shrv.job_name
			
		FROM kb_sales_history_report_view_roii_costs AS shrv
		LEFT JOIN oe_hdr_ud AS oehu ON shrv.order_no = oehu.order_no
		WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
			AND (
				shrv.salesrep_id = @salesrep_id
				OR oehu.override_salesrep_id = @salesrep_id_varchar
			)
		)


		-- Make a list of customers to find rules, based on salesrep assignments and invoice dates
		CREATE TABLE #custs (customer_id DECIMAL(19,0), commission_class_id VARCHAR(8), salesrep_id_varchar VARCHAR(16), salesrep_id INT)
		INSERT INTO #custs (customer_id, commission_class_id, salesrep_id)
		(
			--SELECT DISTINCT shrv.customer_id, shrv.commission_class_id, shrv.salesrep_id_varchar
			--FROM kb_sales_history_report_view_roii_costs AS shrv
			--LEFT JOIN oe_hdr_ud AS oehu ON shrv.order_no = oehu.order_no
			--WHERE 
			--	(	-- Salesrep is assigned to the sale
			--		shrv.salesrep_id_varchar = @salesrep_id_varchar
			--		-- or this salesrep is marked as the override rep on the order header
			--		OR oehu.override_salesrep_id = @salesrep_id_varchar
			--	)
			--	AND shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
			
			---- Hoping this will be faster
			--SELECT DISTINCT bvi.[Customer ID], ic.commission_class_id, bvi.salesrep_id
			--FROM bi_view_invoice AS bvi
			--INNER JOIN kb_view_item_classifications_loc100 AS ic ON bvi.inv_mast_uid = ic.inv_mast_uid
			--LEFT JOIN oe_hdr_ud AS oehu ON bvi.[Order Number] = oehu.order_no
			--WHERE 
			--	(	-- Salesrep is assigned to the sale
			--		bvi.salesrep_id = @salesrep_id
			--		-- or this salesrep is marked as the override rep on the order header
			--		OR oehu.override_salesrep_id = @salesrep_id_varchar
			--	)
			--	AND bvi.[Invoice Date] BETWEEN @commission_start_date AND @commission_end_date

			SELECT DISTINCT customer_id
				,commission_class_id
				,salesrep_id
			FROM #comm_results

		) 
		CREATE CLUSTERED INDEX cx_custs ON #custs (customer_id, commission_class_id, salesrep_id, salesrep_id_varchar);

		UPDATE #custs
		SET salesrep_id_varchar = CONVERT(VARCHAR(16), salesrep_id)
		WHERE salesrep_id IS NOT NULL

		-- Make a cached list of how much each rep is paid (commission_rule_id) based on the customer and commission class (product)
		INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family)
		(
			SELECT '1' AS company_id, c.commission_class_id, c.customer_id, 
				c.salesrep_id, 
				cccr.commission_rule_id, cccr.gets_paid,
				contacts_ud.commission_family AS comm_family
			FROM #custs AS c
			LEFT JOIN contacts_ud ON c.salesrep_id_varchar = contacts_ud.id
			-- Will this inner join undo the override rep work from the #custs table insert?
			LEFT JOIN kb_view_cust_comclass_rep AS cccr
				ON c.customer_id = cccr.customer_id
				AND c.salesrep_id_varchar = cccr.salesrep_id 
				AND c.commission_class_id = cccr.commission_class_id
				AND cccr.salesrep_id = @salesrep_id_varchar
			WHERE company_id = '1' 
		)

		-- Calculate sales rep commission values in the #comm_results temp table with an update statement based on the rules
		UPDATE comres
		SET commissioned_id = @salesrep_id
			,commissioned_person = dbo.kb_fn_get_contact_name(@salesrep_id)
			,comm_family = ccr.comm_family
			,commission_rule_id = ccr.commission_rule_id 
			-- Describe Rule Commission Logic
			,rule_commission_logic = 
				dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--	WHEN 'P' THEN '% of ' 
				--	WHEN 'M' THEN ' * ' 
				--	ELSE ''
				--	END 
				--	+ CASE rd.[source] 				
				--	WHEN 'P' THEN 'gross profit dollars' 
				--	WHEN 'S' THEN 'sales dollars'
				--	ELSE 'unknown'
				--	END
				--END
			,rule_commission_value = 
			CASE rd.break_type 
			WHEN 'E' THEN ROUND(rd.[value],2)
			ELSE 
				CASE rd.factor 
				WHEN 'P' THEN rd.[value] * 0.01 
				WHEN 'M' THEN rd.[value] 
				ELSE 0 
				END
				* CASE rd.[source] 
				WHEN 'P' THEN comres.gross_profit_dollars
				WHEN 'S' THEN comres.sales_price_home
				ELSE 0
				END
			END  
			,special_commission = 
			CASE 
			WHEN ccr.comm_family IN ('DEFAULT', 'All Tile') THEN
				-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
				CASE 
				WHEN -- LV24 Overrides
					-- negative gp pct 
					ISNULL((CASE comres.sales_price_home WHEN 0 THEN NULL ELSE comres.gross_profit_dollars / comres.sales_price_home END),5) <= 0
					-- not an rma
					AND comres.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
					-- job name matches
					AND comres.job_name LIKE '%LV24%' 
				THEN 
					'1% of sales dollars (LV24)'

				WHEN -- negative gp pct 
					ISNULL((CASE comres.sales_price_home WHEN 0 THEN NULL ELSE comres.gross_profit_dollars / comres.sales_price_home END),5) <= 0
					-- not an rma
					AND comres.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
					-- flooring commission class
					AND ic.division = 'Flooring'
					-- commissions are calculated based on margin
					AND rd.[source] = 'P'
				THEN -- calculate a different commission value
					'2% of sales dollars'
				WHEN -- positive gp dollars
					comres.gross_profit_dollars > 0
					-- is an rma or rebill
					AND comres.qty_shipped < 0
					-- flooring commission class
					AND ic.division = 'Flooring'
					-- commissions are calculated based on margin
					AND rd.[source] = 'P'
				THEN -- calculate a different commission value
					'2% of sales dollars (rma/rebill)'
				ELSE -- use the rule's commission value
					'N'
				END
			ELSE 'N' 
			END 
			,adjusted_commission_value = 
			CASE 
			WHEN ccr.comm_family IN ('DEFAULT', 'All Tile') THEN
				-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
				CASE 
				WHEN -- LV24 Overrides
					-- negative gp pct 
					ISNULL((CASE comres.sales_price_home WHEN 0 THEN NULL ELSE comres.gross_profit_dollars / comres.sales_price_home END),5) <= 0
					-- not an rma
					AND comres.qty_shipped > 0 -- rma_flag = 'N' won't work on imported invoices
					-- job name matches
					AND comres.job_name LIKE '%LV24%' 
				THEN 
					0.01 * comres.sales_price_home
				WHEN ( -- negative gp pct 
					ISNULL((CASE comres.sales_price_home WHEN 0 THEN NULL ELSE comres.gross_profit_dollars / comres.sales_price_home END),5) <= 0
					-- not an rma
					AND comres.qty_shipped > 0 -- rma_flag = 'N' won't work on imported invoices
					-- flooring commission class
					AND ic.division = 'Flooring'
					-- commissions are calculated based on margin
					AND rd.[source] = 'P'
				) OR ( -- positive gp dollars
					comres.gross_profit_dollars > 0
					-- is an rma or rebill
					AND comres.qty_shipped < 0
					-- flooring commission class
					AND ic.division = 'Flooring'
					-- commissions are calculated based on margin
					AND rd.[source] = 'P' )
				THEN -- calculate a different commission value
					0.02 * comres.sales_price_home
				ELSE -- use the rule's commission value
					CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
					ELSE 
						CASE rd.factor 
						WHEN 'P' THEN rd.[value] * 0.01 
						WHEN 'M' THEN rd.[value] 
						ELSE 0 
						END
						* CASE rd.[source] 
						WHEN 'P' THEN comres.gross_profit_dollars
						WHEN 'S' THEN comres.sales_price_home
						ELSE 0 
						END
					END
				END 
			ELSE
				-- Normal commission calculation logic
				CASE rd.break_type 
				WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 
					END
					* CASE rd.[source] 
					WHEN 'P' THEN comres.gross_profit_dollars
					WHEN 'S' THEN comres.sales_price_home
					ELSE 0 
					END
				END
			END 
		
		FROM #comm_results AS comres
		INNER JOIN kb_view_item_classifications_loc100 AS ic ON comres.item_id = ic.item_id
		-- DSR commission calculation joins
		INNER JOIN #ccr AS ccr
			ON comres.customer_id = ccr.customer_id
			AND comres.commission_class_id = ccr.commission_class_id
			AND comres.salesrep_id = ccr.salesrep_id
		LEFT JOIN p21_view_commission_rule_detail AS rd
			ON rd.commission_rule_id = ccr.commission_rule_id
			AND rd.delete_flag = 'N'
		
		
		--------------------------------------------------------
		-- Update that #com_results to allow for order header sales rep overrides


		-- TODO: Check for rep override commission rate - throw an error if it's missing


		-- Sales rep order header override commission rates
		CREATE TABLE #rep_override_rates (salesrep_id VARCHAR(16), commission_rule_id VARCHAR(8), comm_family VARCHAR(20))
		CREATE CLUSTERED INDEX idx_rep_override ON #rep_override_rates (salesrep_id, commission_rule_id, comm_family)
		INSERT INTO #rep_override_rates (salesrep_id, commission_rule_id, comm_family) VALUES
			-- Pete Breunig gets 2% of sales on UWH East Park Hospital job overrides, and 1% of sales on Froedtert job overrides
			('8827','S 2.0 P','CCS'),
			-- Rigo Zamudio gets 5% of gross profit dollars on overrides for Rigo/RIU Hotel/Bourbon jobs
			('21563','AT BASE','All Tile')
		-- Make a list of relevant order header sales rep overrides
		CREATE TABLE #rep_override (invoice_line_uid INT, salesrep_id VARCHAR(16), commission_rule_id VARCHAR(8)
		,rule_commission_logic VARCHAR(40)
		,rule_commission_value DECIMAL(19,9)
		,special_commission VARCHAR(255)
		,adjusted_commission_value DECIMAL(19,9))
		CREATE CLUSTERED INDEX idx_rep_override ON #rep_override (invoice_line_uid, salesrep_id, commission_rule_id)
		INSERT INTO #rep_override (invoice_line_uid, salesrep_id, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value)
		(
			SELECT shrv.invoice_line_uid
				,oehu.override_salesrep_id
				,ror.commission_rule_id
				-- Describe Rule Commission Logic
				,dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--	WHEN 'P' THEN '% of ' 
				--	WHEN 'M' THEN ' * ' 
				--	ELSE ''
				--	END 
				--	+ CASE rd.[source] 				
				--	WHEN 'P' THEN 'gross profit dollars' 
				--	WHEN 'S' THEN 'sales dollars'
				--	ELSE 'unknown'
				--	END
				--END
				AS rule_commission_logic,

				CASE rd.break_type 
				WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 
					END
					* CASE rd.[source] 
					WHEN 'P' THEN shrv.gross_profit_dollars
					WHEN 'S' THEN shrv.sales_price_home
					ELSE 0
					END
				END AS rule_commission_value,

				CASE 
				WHEN ror.comm_family = 'All Tile' THEN
					-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
					CASE 
					WHEN -- negative gp pct 
						ISNULL((CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END),5) <= 0
						-- not an rma
						AND shrv.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					THEN -- calculate a different commission value
						'2% of sales dollars'
					WHEN -- positive gp dollars
						shrv.gross_profit_dollars > 0
						-- is an rma or rebill
						AND shrv.qty_shipped < 0
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					THEN -- calculate a different commission value
						'2% of sales dollars (rma/rebill)'
					ELSE -- use the rule's commission value
						'N'
					END
				ELSE 'N' 
				END AS special_commission,

				CASE 
				WHEN ror.comm_family = 'All Tile' THEN
					-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
					CASE 
					WHEN ( -- negative gp pct 
						ISNULL((CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END),5) <= 0
						-- not an rma
						AND shrv.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					) OR ( -- positive gp dollars
						shrv.gross_profit_dollars > 0
						-- is an rma or rebill
						AND shrv.qty_shipped < 0
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P' )
					THEN -- calculate a different commission value
						0.02 * shrv.sales_price_home
					ELSE -- use the rule's commission value
						CASE rd.break_type 
						WHEN 'E' THEN ROUND(rd.[value],2)
						ELSE 
							CASE rd.factor 
							WHEN 'P' THEN rd.[value] * 0.01 
							WHEN 'M' THEN rd.[value] 
							ELSE 0 
							END
							* CASE rd.[source] 
							WHEN 'P' THEN shrv.gross_profit_dollars
							WHEN 'S' THEN shrv.sales_price_home
							ELSE 0 
							END
						END
					END 
				ELSE
					-- Normal commission calculation logic
					CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
					ELSE 
						CASE rd.factor 
						WHEN 'P' THEN rd.[value] * 0.01 
						WHEN 'M' THEN rd.[value] 
						ELSE 0 
						END
						* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0 
						END
					END
				END AS adjusted_commission_value
			FROM kb_sales_history_report_view_roii_costs AS shrv
			INNER JOIN kb_view_item_classifications_loc100 AS ic ON shrv.inv_mast_uid = ic.inv_mast_uid
			INNER JOIN oe_hdr_ud AS oehu ON shrv.order_no = oehu.order_no 
				-- Check only the override rep here because we're calculating numbers.  We can remove the original rep later
				AND oehu.override_salesrep_id = @salesrep_id_varchar 
			LEFT JOIN #rep_override_rates AS ror ON ror.salesrep_id = oehu.override_salesrep_id
			LEFT JOIN commission_rule_detail AS rd ON ror.commission_rule_id = rd.commission_rule_id
			WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
		)

		-- Look for overrides to update to the new rep (this rep) by invoice line UID 
		IF (ISNULL((SELECT COUNT(*) FROM #rep_override AS ro INNER JOIN #comm_results AS cr ON ro.invoice_line_uid = cr.invoice_line_uid)  ,0) > 0)
		BEGIN
			-- Apply order header overrides
			UPDATE cr
			SET cr.commissioned_id = CONVERT(INT, ro.salesrep_id)
				,cr.commissioned_person = dbo.kb_fn_get_contact_name(ro.salesrep_id)
				,cr.comm_family = ror.comm_family
				,cr.commission_rule_id = ro.commission_rule_id
				,cr.rule_commission_logic = ro.rule_commission_logic
				,cr.rule_commission_value = ro.rule_commission_value
				,cr.special_commission = 'Order header override'
				,cr.adjusted_commission_value = ro.rule_commission_value
			FROM #comm_results AS cr
			INNER JOIN #rep_override AS ro ON cr.invoice_line_uid = ro.invoice_line_uid 
			INNER JOIN #rep_override_rates AS ror ON ro.salesrep_id = ror.salesrep_id
			
		END

		-- Look for overrides to remove because this rep had their commission taken away and given to an override rep
		UPDATE cr
		SET cr.commissioned_id = 0
		FROM #comm_results AS cr
		INNER JOIN invoice_hdr AS ih ON cr.invoice_no = ih.invoice_no
		INNER JOIN oe_hdr_ud AS oehu ON ih.order_no = oehu.order_no
		-- Only valid, singular sales reps
		INNER JOIN kb_view_salesrep AS rep ON oehu.override_salesrep_id = rep.salesrep_id
		WHERE rep.salesrep_id_varchar <> @salesrep_id_varchar
			
		-- Delete any extra reps (like the override reps who took sales from this rep)
		DELETE FROM #comm_results WHERE commissioned_id <> @salesrep_id

		-- Order header rep overrides done
		--------------------------------------------------------

		
		
		IF (@salesrep_id IN (1058,1065,8826))
		BEGIN
			-- These sales reps get duplicate payouts which are frustratingly complicated to add
			DELETE FROM #ccr

			---- Old way of doing this (required example customers with typical schedules)
			--INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family)
			--(
			--	SELECT cccr.company_id, 
			--		cccr.commission_class_id, 
			--		cccr.customer_id, 
			--		cccr.salesrep_id, 
			--		cccr.commission_rule_id, 
			--		'Y' AS gets_paid, 
			--		'CCS' AS comm_family
			--	FROM kb_view_cust_comclass_rep AS cccr
			--	LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = cccr.commission_class_id
			--	WHERE cccr.company_id = '1' AND iccu.division IN ('Pad','Supplies')
			--		-- Use example customers (not ones that are actually duplicate payouts)
			--		AND customer_id IN (1186075, 1112334, 1052024)
			--)
			--UPDATE #ccr SET commission_rule_id = 'S 1.0 P'

			-- Rep # 8826	/ Mark Ames gets		Supplies at 1% of Sales for				corp # 1101068 Carpet Decorators
			INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family) 
				( SELECT '1', iccu.commission_class_id, c.customer_id, 8826, 'S 1.0 P', 'Y', 'CCS'
				FROM kb_view_customer AS c, item_commission_class_ud AS iccu
				WHERE c.corp_address_id = 1101068 AND c.delete_flag = 'N' AND iccu.division = 'Supplies' )

			-- Rep # 1058	/ Jerry Ewing gets		Supplies at 1% of Sales for				corp # 3000610 America's Floor Source
			INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family) 
				( SELECT '1', iccu.commission_class_id, c.customer_id, 1058, 'S 1.0 P', 'Y', 'CCS'
				FROM kb_view_customer AS c, item_commission_class_ud AS iccu
				WHERE c.corp_address_id = 3000610 AND c.delete_flag = 'N' AND iccu.division = 'Supplies' )

			-- Rep # 1065	/ Andy Thuston gets		Supplies at 1% of Sales for				corp # 1050988 Carpet Tech
			INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family) 
				( SELECT '1', iccu.commission_class_id, c.customer_id, 1065, 'S 1.0 P', 'Y', 'CCS'
				FROM kb_view_customer AS c, item_commission_class_ud AS iccu
				WHERE c.corp_address_id = 1050988 AND c.delete_flag = 'N' AND iccu.division = 'Supplies' )

			-- Remove irrelevant exceptions
			DELETE FROM #ccr WHERE salesrep_id <> @salesrep_id

			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			-- Salesrep Duplicate Payout
			(
			SELECT 
				shrv.invoice_line_uid
				,'Salesrep (duplicate payout)' AS commission_type
				,ccr.salesrep_id AS commissioned_id
				--,CASE shrv.corp_address_id 
				--	WHEN 3000610 THEN 'Jerry Ewing'
				--	WHEN 1101068 THEN 'Mark Ames'
				--	WHEN 1050988 THEN 'Andy Thuston' 
				--	END AS commissioned_person
				,dup_rep.salesrep_name AS commissioned_person
				,shrv.salesrep_id -- Show the actual sales rep assigned to the sale here, since the commissioned_person is now the column to use
				,shrv.salesrep_name
				,shrv.manager_id AS sales_manager_id
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date 
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,ccr.comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				,ccr.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--	WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--		WHEN 'P' THEN '% of ' 
				--		WHEN 'M' THEN ' * ' 
				--		ELSE ''
				--		END 
				--	+ CASE rd.[source] 				
				--		WHEN 'P' THEN 'gross profit dollars' 
				--		WHEN 'S' THEN 'sales dollars'
				--		ELSE 'unknown'
				--		END
				--END
				AS rule_commission_logic,

				CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 END
					* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0
					END
				END AS rule_commission_value,

				'N' AS special_commission,

				CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 END
					* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0
					END
				END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			INNER JOIN #ccr AS ccr
				ON shrv.company_id = ccr.company_id 
				AND shrv.commission_class_id = ccr.commission_class_id
				AND shrv.customer_id = ccr.customer_id
				---- (old logic) Don't join on customer_id because those were faked for the purpose of finding their commission rule ID
				--AND ccr.salesrep_id = CASE shrv.corp_address_id 
				--	-- Jerry Ewing gets supplies only from America's Floor Source
				--	WHEN 3000610 THEN 1058
				--	-- Mark Ames gets supplies only from Carpet Decorators
				--	WHEN 1101068 THEN 8826
				--	-- Andy Thuston gets supplies only from Carpet Tech
				--	WHEN 1050988 THEN 1065 
				--	-- Joe Chervenka gets Carpet City Eau Claire
				--	WHEN 1034300 THEN 1084
				--	END
			LEFT JOIN p21_view_commission_rule_detail AS rd
				ON rd.commission_rule_id = ccr.commission_rule_id
				AND rd.delete_flag = 'N'
			LEFT JOIN item_commission_class_ud AS iccu
				ON iccu.commission_class_id = shrv.commission_class_id
			LEFT JOIN kb_view_salesrep AS dup_rep
				ON ccr.salesrep_id = dup_rep.salesrep_id

			WHERE 
				---- (old logic) Include only the three weird corporate accounts
				--(	-- Jerry Ewing gets America's Floor Source Supplies
				--	(shrv.corp_address_id = 3000610 AND shrv.salesrep_id <> 1058 AND iccu.division = 'Supplies') OR
				--	-- Mark Ames gets Carpet Decorators Supplies
				--	(shrv.corp_address_id = 1101068 AND shrv.salesrep_id <> 8826 AND iccu.division = 'Supplies') OR
				--	-- Andy Thuston gets Carpet Tech Supplies
				--	(shrv.corp_address_id = 1050988 AND shrv.salesrep_id <> 1065 AND iccu.division = 'Supplies') OR
				--	-- Joe Chervenka gets Carpet City - Eau Claire ONLY, padding and supplies, but only ones he hasn't gotten already in Green Bay
				--	(shrv.customer_id = 1034309 AND shrv.sales_location_id <> 121)
				--) AND
				ccr.salesrep_id IS NOT NULL
				-- Prevent duplicate payouts where the duplicate is actually the primary payee
				AND ccr.salesrep_id <> shrv.salesrep_id
				AND shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
			)
		END

		IF (@sales_manager_id IS NOT NULL)
		BEGIN	
			-- Clear this table
			DELETE FROM #ccr
			-- Store the commission information for these here, for now, until there's clarity on how it will be set going forward
			INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family) VALUES
			-- Sales Mgr # 1069 Donny Ashley at commission rate of 0.5% of Sales
			('1', NULL, NULL, 1069, 'S 0.5 P', 'Y', 'CCS')

			-- Remove any salesrep payouts for a sales manager that would cartesian because the sales manager is also marked as the sales rep for that customer/product combination
			UPDATE cr
			SET comm_family = 'DELETE'
			FROM #comm_results AS cr
			INNER JOIN kb_table_sales_manager_values_all AS smv 
				ON dbo.kb_fn_get_sales_manager_value(cr.commissioned_id, NULL, cr.commission_class_id) = smv.sales_manager_value
				AND smv.salesrep_id = @sales_manager_id
			
			DELETE FROM #comm_results WHERE comm_family = 'DELETE'

			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			(
			-- Sales Manager regular commission
			SELECT 
				shrv.invoice_line_uid
				,'Sales Manager' AS commission_type
				,kb_table_sales_manager_values_all.salesrep_id AS commissioned_id
				,mgr.salesrep_name AS commissioned_person
				,shrv.salesrep_id
				,shrv.salesrep_name
				-- Use the one from this table because the one on SHRV may be different due to the cartesian
				,kb_table_sales_manager_values_all.salesrep_id AS sales_manager_id
				-- Use the name from SHRV because it will show both names in the event of a cartesian
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,ccr.comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				/********************
				Commission for the Sales Manager */
				,ccr.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--	WHEN 'P' THEN '% of ' 
				--	WHEN 'M' THEN ' * ' 
				--	ELSE ''
				--	END 
				--	+ CASE rd.[source] 				
				--	WHEN 'P' THEN 'gross profit dollars' 
				--	WHEN 'S' THEN 'sales dollars'
				--	ELSE 'unknown'
				--	END
				--END
				AS rule_commission_logic,

				CASE rd.break_type 
				WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 
					END
					* CASE rd.[source] 
					WHEN 'P' THEN shrv.gross_profit_dollars
					WHEN 'S' THEN shrv.sales_price_home
					ELSE 0
					END
				END AS rule_commission_value,

				'N' AS special_commission,

				CASE rd.break_type 
				WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 
					END
					* CASE rd.[source] 
					WHEN 'P' THEN shrv.gross_profit_dollars
					WHEN 'S' THEN shrv.sales_price_home
					ELSE 0 
					END
				END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			-- Run for this sales manager only, according to the cartesianing assignment method
			INNER JOIN kb_table_sales_manager_values_all 
				ON dbo.kb_fn_get_sales_manager_value(NULL, shrv.salesrep_id_varchar, shrv.commission_class_id) = kb_table_sales_manager_values_all.sales_manager_value
				AND kb_table_sales_manager_values_all.salesrep_id = @sales_manager_id
			INNER JOIN kb_view_salesrep AS mgr ON mgr.salesrep_id = @sales_manager_id
			INNER JOIN p21_view_invoice_hdr AS ih ON ih.invoice_no = shrv.invoice_no
			LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = shrv.commission_class_id
			INNER JOIN kb_view_item_classifications_loc100 AS ic ON shrv.inv_mast_uid = ic.inv_mast_uid
			LEFT JOIN #ccr AS ccr -- Only joined with salesrep (mgr) ID, but can consider joining on commission class or customer in the future if the table is built out further
				ON ccr.salesrep_id = kb_table_sales_manager_values_all.salesrep_id
				-- AND (ccr.commission_class_id IS NULL OR ccr.commission_class_id = shrv.commission_class_id)
				-- AND (ccr.customer_id IS NULL OR ccr.customer_id = shrv.commission_class_id)
			LEFT JOIN p21_view_commission_rule_detail AS rd
				ON rd.commission_rule_id = ccr.commission_rule_id
				AND rd.delete_flag = 'N'

			WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
			)
		END
	
		DROP TABLE #custs
		DROP TABLE #rep_override
		DROP TABLE #rep_override_rates
	END
	
	ELSE IF (@branch_id IS NOT NULL 
		OR @regional_branch_manager_id IS NOT NULL 
		) 
	BEGIN /************* Branch / Regional Branch / Regional Ops Manager Runs *************/
		
		DECLARE @branch_mgr_user VARCHAR(50) = (SELECT branch_manager FROM kb_table_ccs_locations WHERE location_id = @branch_id)
		DECLARE @bm_comm_sched_uid INT = (SELECT commission_schedule_uid FROM kb_table_ccs_locations WHERE location_id = @branch_id)
		--DECLARE @rm_comm_scheds INT = (SELECT COUNT(DISTINCT rm_commission_schedule_uid) FROM kb_table_ccs_locations WHERE regional_manager = @regional_branch_manager_id AND rm_commission_schedule_uid IS NULL)
		--DECLARE @rom_comm_sched_uid INT = 0 -- Don't have guidance on their commission rates 
	
		-- Branch / Branch Mgr / Regional Ops Mgr validation
		IF (@branch_id IS NOT NULL 
			AND (SELECT location_id FROM kb_table_ccs_locations WHERE location_id = @branch_id) IS NULL)
			SET @error_explanation = 'Branch ' + CONVERT(VARCHAR(19), @branch_id) + ' is not set up in kb_table_ccs_locations.'
		ELSE IF (@branch_id IS NOT NULL 
			AND @bm_comm_sched_uid IS NULL)
			SET @error_explanation = 'Branch ' + CONVERT(VARCHAR(19), @branch_id) + ' does not have a commission schedule set in kb_table_ccs_locations.'
		ELSE IF (@regional_branch_manager_id IS NOT NULL
			AND (SELECT TOP 1 regional_manager  FROM kb_table_ccs_locations WHERE regional_manager = @regional_branch_manager_id) IS NULL)
			SET @error_explanation = 'Regional Manager ' + @regional_branch_manager_id + ' is not set up in kb_table_ccs_locations.'
		ELSE IF (@regional_branch_manager_id IS NOT NULL
			AND (SELECT COUNT(*) FROM kb_table_ccs_locations WHERE regional_manager = @regional_branch_manager_id AND rm_commission_schedule_uid IS NULL) > 0)
			SET @error_explanation = 'Regional Manager ' + @regional_branch_manager_id + ' does not have all his/her commission schedules set in kb_table_ccs_locations.'
		ELSE IF (@branch_id IS NOT NULL 
			AND (ISNULL(@regional_branch_manager_id, @branch_mgr_user) <> @branch_mgr_user)
			)
			SET @error_explanation = 'This was attempted to be run for ' 
				+ ISNULL(@branch_mgr_user,'')
				+ '/' + ISNULL(@regional_branch_manager_id,'')
				+ ', but branch commission reports cannot be run for different users at the same time.'
		
		IF @error_explanation IS NOT NULL
		BEGIN
			RAISERROR(@error_explanation, 12, 1)
			RETURN
		END

		-- Run the branch manager commission
		IF (@branch_id IS NOT NULL)
		BEGIN

			-- Make a table of the location overrides to handle Carpet Weavers' EDI order exceptions
			CREATE TABLE #invoice_loc_override (invoice_no VARCHAR(10), location_id DECIMAL(19,0), override_desc VARCHAR(100))
			CREATE CLUSTERED INDEX idx_ilo ON #invoice_loc_override (invoice_no, location_id, override_desc)
			INSERT INTO #invoice_loc_override (invoice_no, location_id, override_desc)
			(
				SELECT shrv.invoice_no, 
					CASE oeh.ship2_city
					-- Per Cheryl: "All Carpet Weavers except for Bourbonnais go to John Simon, Bourbonnais goes to Marty Elrod. This across the board."
					-- Bourbonnais goes to 141/Hammond,IN/Marty Elrod
					WHEN 'BOURBONNAIS' THEN 141
					-- all other ship2 cities go to 106/Springfield,IL/John Simon
					ELSE 106 END AS location_id,
					'Carpet Weavers EDI' AS override_desc
				FROM kb_sales_history_report_view_roii_costs AS shrv
				LEFT JOIN oe_hdr AS oeh ON shrv.order_no = oeh.order_no
				WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
					-- Only EDI orders
					AND shrv.order_source = 'EDI'
					-- Carpet Weavers' corporate 
					AND shrv.corp_address_id = 1046060
			)

			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			(
			SELECT 
				shrv.invoice_line_uid
				,'Branch Manager' AS commission_type
				,COALESCE(invoice_loc_override.location_id, shrv.sales_location_id) AS commissioned_id
				,bmu.[name] AS commissioned_person
				,shrv.salesrep_id
				,shrv.salesrep_name
				,shrv.manager_id AS sales_manager_id
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,cloc.branch_mgr_comm_family AS comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				/********************
				Commission for the Branch Manager */
				,branch_mgr_commission.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,branch_mgr_commission.commission_logic AS rule_commission_logic
				,branch_mgr_commission.multiplier_value * CASE branch_mgr_commission.multiplier_target 
					WHEN 'gross profit dollars' THEN shrv.gross_profit_dollars 
					WHEN 'sales dollars' THEN shrv.sales_price_home
					ELSE 0
					END AS rule_commission_value
				-- Mention location overrides here
				,CASE WHEN invoice_loc_override.location_id IS NULL THEN NULL
					ELSE 'Location overridden from ' 
						+ CONVERT(VARCHAR(19),shrv.sales_location_id)
						+ ' for ' + invoice_loc_override.override_desc END AS special_commission
				,branch_mgr_commission.multiplier_value * CASE branch_mgr_commission.multiplier_target 
					WHEN 'gross profit dollars' THEN shrv.gross_profit_dollars 
					WHEN 'sales dollars' THEN shrv.sales_price_home
					ELSE 0
					END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			LEFT JOIN #invoice_loc_override AS invoice_loc_override ON shrv.invoice_no = invoice_loc_override.invoice_no
			INNER JOIN p21_view_invoice_hdr AS ih ON ih.invoice_no = shrv.invoice_no
			LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = shrv.commission_class_id
			INNER JOIN kb_view_item_classifications_loc100 AS ic ON shrv.inv_mast_uid = ic.inv_mast_uid
			-- Handle location overrides here
			LEFT JOIN kb_table_ccs_locations AS cloc ON cloc.location_id = COALESCE(invoice_loc_override.location_id, shrv.sales_location_id) 
			CROSS APPLY dbo.kb_fnt_commission_schedule_details(NULL, cloc.commission_schedule_uid ) AS branch_mgr_commission
			LEFT JOIN kb_view_users AS bmu ON bmu.id = cloc.branch_manager
		
			WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
				-- Have to use the COALESCE instead so this takes into account the location overrides
				--AND shrv.sales_location_id = @branch_id
				AND COALESCE(invoice_loc_override.location_id, shrv.sales_location_id) = @branch_id
				AND branch_mgr_commission.commission_class_id = shrv.commission_class_id 
				AND ISNULL(branch_mgr_commission.multiplier_value, 0) > 0.00
			)
		END


		-- Branch manager duplicate payout exceptions
		IF (@branch_id = 121)
		BEGIN
			-- This branch manager gets duplicate payouts which are frustratingly complicated to add
			DELETE FROM #ccr

			-- Branch # 121 Rep # 1084 / Joe Chervenka gets	Padding & Supplies at 1% of Sales for	cust # 1034309 Carpet City Eau Claire (only if it's not his location already)
			INSERT INTO #ccr (company_id, commission_class_id, customer_id, salesrep_id, commission_rule_id, gets_paid, comm_family)
			(
				SELECT '1' AS company_id, 
					iccu.commission_class_id,
					1034309 AS customer_id,
					121 AS salesrep_id,
					'S 1.0 P' AS commission_rule_id, 
					'Y' AS gets_paid, 
					'CCS' AS comm_family
				FROM item_commission_class_ud AS iccu
				WHERE iccu.division IN ('Pad','Supplies')
			)

			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			-- Branch Manager Duplicate Payout
			(
			SELECT 
				shrv.invoice_line_uid
				,'Branch Manager (duplicate payout)' AS commission_type
				,ccr.salesrep_id AS commissioned_id
				--,CASE shrv.corp_address_id 
				--	WHEN 3000610 THEN 'Jerry Ewing'
				--	WHEN 1101068 THEN 'Mark Ames'
				--	WHEN 1050988 THEN 'Andy Thuston' 
				--	WHEN 1034300 THEN 'Joe Chervenka'
				--	END AS commissioned_person
				,bmu.[name] AS commissioned_person
				,shrv.salesrep_id -- Show the actual sales rep assigned to the sale here, since the commissioned_person is now the column to use
				,shrv.salesrep_name
				,shrv.manager_id AS sales_manager_id
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date 
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,ccr.comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				,ccr.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--	WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--		WHEN 'P' THEN '% of ' 
				--		WHEN 'M' THEN ' * ' 
				--		ELSE ''
				--		END 
				--	+ CASE rd.[source] 				
				--		WHEN 'P' THEN 'gross profit dollars' 
				--		WHEN 'S' THEN 'sales dollars'
				--		ELSE 'unknown'
				--		END
				--END
				AS rule_commission_logic,

				CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 END
					* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0
					END
				END AS rule_commission_value,

				'N' AS special_commission,

				CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 END
					* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0
					END
				END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			INNER JOIN #ccr AS ccr
				ON shrv.company_id = ccr.company_id 
				AND shrv.commission_class_id = ccr.commission_class_id
				AND ccr.customer_id = shrv.customer_id
				---- (old logic) Don't join on customer_id because those were faked for the purpose of finding their commission rule ID
				--AND ccr.salesrep_id = CASE shrv.corp_address_id 
				---- Jerry Ewing gets supplies only from America's Floor Source
				--WHEN 3000610 THEN 1058
				---- Mark Ames gets supplies only from Carpet Decorators
				--WHEN 1101068 THEN 8826
				---- Andy Thuston gets supplies only from Carpet Tech
				--WHEN 1050988 THEN 1065 
				---- Joe Chervenka gets Carpet City Eau Claire
				--WHEN 1034300 THEN 1084
				--END
			LEFT JOIN p21_view_commission_rule_detail AS rd
				ON rd.commission_rule_id = ccr.commission_rule_id
				AND rd.delete_flag = 'N'
			LEFT JOIN item_commission_class_ud AS iccu
				ON iccu.commission_class_id = shrv.commission_class_id
			LEFT JOIN kb_table_ccs_locations AS cloc ON cloc.location_id = ccr.salesrep_id 
			LEFT JOIN kb_view_users AS bmu ON bmu.id = cloc.branch_manager


			WHERE 
				---- (old logic) Include only the three weird corporate accounts
				--(	-- Jerry Ewing gets America's Floor Source Supplies
				--	(shrv.corp_address_id = 3000610 AND shrv.salesrep_id <> 1058 AND iccu.division = 'Supplies') OR
				--	-- Mark Ames gets Carpet Decorators Supplies
				--	(shrv.corp_address_id = 1101068 AND shrv.salesrep_id <> 8826 AND iccu.division = 'Supplies') OR
				--	-- Andy Thuston gets Carpet Tech Supplies
				--	(shrv.corp_address_id = 1050988 AND shrv.salesrep_id <> 1065 AND iccu.division = 'Supplies') OR
				--	-- Joe Chervenka gets Carpet City - Eau Claire ONLY, padding and supplies, but only ones he hasn't gotten already in Green Bay
				--	(shrv.customer_id = 1034309 AND shrv.sales_location_id <> 121)
				--) AND
				ccr.salesrep_id IS NOT NULL
				-- Prevent duplicate payouts where the duplicate is actually the primary payee
				AND ccr.salesrep_id <> shrv.sales_location_id
				AND shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
			)
		END


		-- Run the regional branch manager commission
		IF (@regional_branch_manager_id IS NOT NULL)
		BEGIN
			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			(
			SELECT 
				shrv.invoice_line_uid
				,'Regional Branch Manager' AS commission_type
				,@regional_branch_manager_id AS commissioned_id
				,null AS commissioned_person
				,shrv.salesrep_id
				,shrv.salesrep_name
				,shrv.manager_id AS sales_manager_id
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,cloc.branch_mgr_comm_family AS comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				/********************
				Commission for the Branch Manager */
				,reg_mgr_commission.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,reg_mgr_commission.commission_logic AS rule_commission_logic
				,reg_mgr_commission.multiplier_value * CASE reg_mgr_commission.multiplier_target 
					WHEN 'gross profit dollars' THEN shrv.gross_profit_dollars 
					WHEN 'sales dollars' THEN shrv.sales_price_home
					ELSE 0
					END AS rule_commission_value
				,null AS special_commission
				,reg_mgr_commission.multiplier_value * CASE reg_mgr_commission.multiplier_target 
					WHEN 'gross profit dollars' THEN shrv.gross_profit_dollars 
					WHEN 'sales dollars' THEN shrv.sales_price_home
					ELSE 0
					END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			INNER JOIN p21_view_invoice_hdr AS ih ON ih.invoice_no = shrv.invoice_no
			LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = shrv.commission_class_id
			INNER JOIN kb_view_item_classifications_loc100 AS ic ON shrv.inv_mast_uid = ic.inv_mast_uid
			LEFT JOIN kb_table_ccs_locations AS cloc ON CONVERT(DECIMAL(19,0),cloc.location_id) = shrv.sales_location_id 
			CROSS APPLY dbo.kb_fnt_commission_schedule_details(NULL, cloc.rm_commission_schedule_uid) AS reg_mgr_commission
			LEFT JOIN kb_view_users AS bmu ON bmu.id = cloc.branch_manager
		
			WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
				AND cloc.regional_manager = @regional_branch_manager_id
				AND reg_mgr_commission.commission_class_id = shrv.commission_class_id 
				AND ISNULL(reg_mgr_commission.multiplier_value, 0) > 0.00
			)
		END

	END
	
	ELSE IF (@other_manager_id IS NOT NULL) 
	BEGIN /************* Other Manager Runs *************/	
			-- Clear this table
			DELETE FROM #ccr
			-- Store the commission information for these here, for now, until there's clarity on how it will be set going forward
			INSERT INTO #ccr (company_id, salesrep_id, commission_rule_id, gets_paid, comm_family, mgr_user_id, mgr_sales_where_clause_description) VALUES
			-- # 1006 Steve Rosenthal at commission rate of 0.15% of gross sales (0.0015 x sales) for all sales reps EXCLUDING Kevin Isken as a rep/mgr
			('1', 1006, 'S 0.15 P', 'Y', 'All Tile', 'SROSENTHAL', 'AND ic.division = ''Flooring'' AND ISNULL(shrv.salesrep_id,0) <> 1049 AND ISNULL(shrv.manager_id,'''') <> ''1049''' )
			-- # Tony Basic at commission rate of 

		IF (@other_manager_id IN (SELECT mgr_user_id FROM #ccr))
		BEGIN
			DECLARE @other_manager_name AS VARCHAR(40) = (SELECT [name] FROM kb_view_users WHERE id = @other_manager_id)
			-- Calculate Steve's commission as 0.0015 x Flooring Sales for all sales reps EXCLUDING Kevin Isken as a rep/mgr
			INSERT INTO #comm_results (invoice_line_uid, commission_type, commissioned_id, commissioned_person, salesrep_id, salesrep_name, sales_manager_id, sales_manager_name, sales_location_id, customer_id, 
			customer_name, invoice_date, invoice_no, line_no, manufacturer_name, item_id, commission_class_id, product_group_desc, qty_shipped, base_unit, sales_price_home, line_other_cost_home,
			gross_profit_dollars, gp_pct, rma_flag, linked_to_rma, rebilled_flag, comm_family, commission_rule_id, rule_commission_logic, rule_commission_value, special_commission, adjusted_commission_value )
			(
			-- Salesrep Commission (normal)
			SELECT 
				shrv.invoice_line_uid
				,'Other Manager' AS commission_type
				,ccr.salesrep_id AS commissioned_id
				,@other_manager_name AS commissioned_person
				,shrv.salesrep_id
				,shrv.salesrep_name
				,shrv.manager_id AS sales_manager_id
				,shrv.manager_name AS sales_manager_name
				,shrv.sales_location_id
				,shrv.customer_id
				,shrv.customer_name
				,shrv.invoice_date
				,shrv.invoice_no
				,shrv.line_no
				,shrv.manufacturer_name
				,shrv.item_id
				,shrv.commission_class_id
				,shrv.product_group_desc
				,shrv.qty_shipped
				,shrv.base_unit
				,shrv.sales_price_home
				,shrv.line_other_cost_home
				,shrv.gross_profit_dollars
				,CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END AS gp_pct
				,shrv.rma_flag
				,shrv.linked_to_rma
				,shrv.rebilled_flag
				,ccr.comm_family AS comm_family
				--,shrv.rewards_flag
				--,shrv.oe_line_rewards_flag
				--,shrv.rebate_flag
				--,shrv.incentive_rewards
				--,shrv.coop_rewards
				/********************
				Commission for the Sales Rep */
				,ccr.commission_rule_id AS commission_rule_id
				-- Describe Rule Commission Logic
				,dbo.kb_fn_get_comm_rule_payout_rate_description(rd.commission_rule_id,NULL)
				--CASE rd.break_type
				--WHEN 'E' THEN FORMAT(rd.[value],'C')  + ' exact per line'
				--ELSE 
				--	CAST(CAST(rd.[value] AS DECIMAL(5,2)) AS VARCHAR) 
				--	+ CASE rd.factor 
				--	WHEN 'P' THEN '% of ' 
				--	WHEN 'M' THEN ' * ' 
				--	ELSE ''
				--	END 
				--	+ CASE rd.[source] 				
				--	WHEN 'P' THEN 'gross profit dollars' 
				--	WHEN 'S' THEN 'sales dollars'
				--	ELSE 'unknown'
				--	END
				--END
				AS rule_commission_logic,

				CASE rd.break_type 
				WHEN 'E' THEN ROUND(rd.[value],2)
				ELSE 
					CASE rd.factor 
					WHEN 'P' THEN rd.[value] * 0.01 
					WHEN 'M' THEN rd.[value] 
					ELSE 0 
					END
					* CASE rd.[source] 
					WHEN 'P' THEN shrv.gross_profit_dollars
					WHEN 'S' THEN shrv.sales_price_home
					ELSE 0
					END
				END AS rule_commission_value,

				CASE 
				WHEN ccr.comm_family = 'All Tile' THEN
					-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
					CASE 
					WHEN -- negative gp pct 
						ISNULL((CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END),5) <= 0
						-- not an rma
						AND shrv.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					THEN -- calculate a different commission value
						'2% of sales dollars'
					WHEN -- positive gp dollars
						shrv.gross_profit_dollars > 0
						-- is an rma or rebill
						AND shrv.qty_shipped < 0
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					THEN -- calculate a different commission value
						'2% of sales dollars (rma/rebill)'
					ELSE -- use the rule's commission value
						'N'
					END
				ELSE 'N' 
				END AS special_commission,

				CASE 
				WHEN ccr.comm_family = 'All Tile' THEN
					-- Flooring-specific logic to handle negative margins and RMAs on them conditionally
					CASE 
					WHEN ( -- negative gp pct 
						ISNULL((CASE shrv.sales_price_home WHEN 0 THEN NULL ELSE shrv.gross_profit_dollars / shrv.sales_price_home END),5) <= 0
						-- not an rma
						AND shrv.qty_shipped > 0 -- shrv.rma_flag = 'N' won't work on imported invoices
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P'
					) OR ( -- positive gp dollars
						shrv.gross_profit_dollars > 0
						-- is an rma or rebill
						AND shrv.qty_shipped < 0
						-- flooring commission class
						AND ic.division = 'Flooring'
						-- commissions are calculated based on margin
						AND rd.[source] = 'P' )
					THEN -- calculate a different commission value
						0.02 * shrv.sales_price_home
					ELSE -- use the rule's commission value
						CASE rd.break_type 
						WHEN 'E' THEN ROUND(rd.[value],2)
						ELSE 
							CASE rd.factor 
							WHEN 'P' THEN rd.[value] * 0.01 
							WHEN 'M' THEN rd.[value] 
							ELSE 0 
							END
							* CASE rd.[source] 
							WHEN 'P' THEN shrv.gross_profit_dollars
							WHEN 'S' THEN shrv.sales_price_home
							ELSE 0 
							END
						END
					END 
				ELSE
					-- Normal commission calculation logic
					CASE rd.break_type 
					WHEN 'E' THEN ROUND(rd.[value],2)
					ELSE 
						CASE rd.factor 
						WHEN 'P' THEN rd.[value] * 0.01 
						WHEN 'M' THEN rd.[value] 
						ELSE 0 
						END
						* CASE rd.[source] 
						WHEN 'P' THEN shrv.gross_profit_dollars
						WHEN 'S' THEN shrv.sales_price_home
						ELSE 0 
						END
					END
				END AS adjusted_commission_value

			FROM kb_sales_history_report_view_roii_costs AS shrv
			INNER JOIN p21_view_invoice_hdr AS ih ON ih.invoice_no = shrv.invoice_no
			LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = shrv.commission_class_id
			INNER JOIN kb_view_item_classifications_loc100 AS ic ON shrv.inv_mast_uid = ic.inv_mast_uid
			INNER JOIN #ccr AS ccr ON shrv.company_id = ccr.company_id
			LEFT JOIN p21_view_commission_rule_detail AS rd
				ON rd.commission_rule_id = ccr.commission_rule_id
				AND rd.delete_flag = 'N'
		
			WHERE shrv.invoice_date BETWEEN @commission_start_date AND @commission_end_date
				AND ic.division = 'Flooring'
				AND ISNULL(shrv.salesrep_id,0) <> 1049
				-- Took a shortcut here because I checked if Kevin Isken is ever one of multiple sales managers using this: 
				--SELECT cccs.customer_id, cccs.salesrep_id, cccs.commission_class_id
				--FROM kb_table_customer_comclass_salesrep AS cccs
				--LEFT JOIN kb_table_sales_manager_values_all AS smva_KI
				--	ON cccs.sales_manager_value = smva_KI.sales_manager_value
				--	AND smva_KI.salesrep_id = 1049
				--WHERE smva_KI.sales_manager_value <> 1024
	
				AND ISNULL(shrv.manager_id,'') <> '1049'
			)
		END
		ELSE
		BEGIN
			SET @error_explanation = 'Other manager ' + @other_manager_id + ' calculation is not defined yet.'
			RAISERROR(@error_explanation, 12, 1)
			RETURN
		END

	END
	
	ELSE
	BEGIN /************* No commission rep/branch/etc selected *************/
		SET @error_explanation = 'No sales rep, sales manager, branch manager, regional branch manager, regional operations manager or other manager specified.'
		RAISERROR(@error_explanation, 12, 1)
		RETURN
	END

	SELECT * FROM #comm_results

	DROP TABLE #ccr
	DROP TABLE #comm_results
	
END



