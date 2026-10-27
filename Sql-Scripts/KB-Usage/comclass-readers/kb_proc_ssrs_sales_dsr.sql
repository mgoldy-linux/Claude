CREATE PROC kb_proc_ssrs_sales_dsr ( @user_id VARCHAR(80), @grouping VARCHAR(40) )
AS
BEGIN
DECLARE @mtd_start AS DATETIME, @mtd_end AS DATETIME, @lyfm_start AS DATETIME,
	@lyfm_end AS DATETIME, @ytd_start AS DATETIME, @ytd_end AS DATETIME, 
	@lytd_start AS DATETIME, @lytd_end AS DATETIME,
	@salesrep_id AS INT, @salesrep_id_varchar AS VARCHAR(16)

SET @mtd_start = dbo.kb_fn_date_rng_calc(GetDate(), 'mtd_start')
SET @mtd_end = dbo.kb_fn_date_rng_calc(GetDate(), 'mtd_end')
SET @lyfm_start = dbo.kb_fn_date_rng_calc(GetDate(), 'lyfm_start')
SET @lyfm_end = dbo.kb_fn_date_rng_calc(GetDate(), 'lyfm_end')
SET @ytd_start = dbo.kb_fn_date_rng_calc(GetDate(), 'ytd_start')
SET @ytd_end = dbo.kb_fn_date_rng_calc(GetDate(), 'ytd_end')
SET @lytd_start = dbo.kb_fn_date_rng_calc(GetDate(), 'lytd_start')
SET @lytd_end = dbo.kb_fn_date_rng_calc(GetDate(), 'lytd_end')

SET @salesrep_id_varchar = (SELECT su.salesrep_id FROM users_ud AS su WHERE su.id = @user_id)
SET @salesrep_id = CONVERT(INT, @salesrep_id)


IF OBJECT_ID ('tempdb..#psales') IS NOT NULL 
	DROP TABLE #psales

CREATE TABLE #psales (catname VARCHAR(159), sales_price_home DECIMAL(38,6), invoice_date DATETIME)

-- Check if this is a sales manager
IF (SELECT 1 FROM kb_table_sales_manager_values WHERE salesrep_id_varchar = @salesrep_id_varchar) = 1
BEGIN
	-- Create Table of this sales rep AND MANAGER to run for Manufacturer
	IF (@grouping = 'manufacturer')
	BEGIN
		-- Sales manager is assigned as a sales rep
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
			(
				SELECT shrv.manufacturer_name AS catname,
					sales_price_home,
					invoice_date
				FROM kb_sales_history_report_view AS shrv
				WHERE shrv.salesrep_id_varchar = @salesrep_id_varchar 
					AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
			)
		-- Sales manager is assigned as a sales manager and NOT a rep
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
			(
				SELECT shrv.manufacturer_name AS catname,
					sales_price_home,
					invoice_date
				FROM kb_sales_history_report_view AS shrv
				INNER JOIN kb_table_customer_comclass_salesrep AS cccs 
					ON cccs.salesrep_id = shrv.salesrep_id_varchar
					AND cccs.commission_class_id = dbo.kb_fn_comclass_convert(shrv.commission_class_id) -- important to convert to not ignore samples
					AND cccs.customer_id = shrv.customer_id
				INNER JOIN kb_table_sales_manager_values_all AS smva 
					ON smva.sales_manager_value = cccs.sales_manager_value --dbo.kb_fn_get_sales_manager_value(NULL,shrv.salesrep_id_varchar,shrv.commission_class_id)
					AND smva.salesrep_id_varchar = @salesrep_id_varchar
				WHERE shrv.salesrep_id_varchar <> @salesrep_id_varchar 
					AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
			)
	END
	-- Create Table of this sales rep AND MANAGER to run for Customer
	IF (@grouping = 'customer')
	BEGIN
		-- Sales manager is assigned as a sales rep
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
		(
			SELECT shrv.customer_name + ' (' + CONVERT(VARCHAR(19),shrv.customer_id ) 
					+ ') in ' +  addr.phys_city + ', ' + addr.phys_state AS catname,
				sales_price_home,
				invoice_date
			FROM kb_sales_history_report_view AS shrv
			INNER JOIN [address] AS addr ON addr.id = shrv.customer_id
			WHERE shrv.salesrep_id_varchar = @salesrep_id_varchar 
				AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
		)
		-- Sales manager is assigned as a sales manager and NOT a rep
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
		(
			SELECT shrv.customer_name + ' (' + CONVERT(VARCHAR(19),shrv.customer_id ) 
					+ ') in ' +  addr.phys_city + ', ' + addr.phys_state AS catname,
				sales_price_home,
				invoice_date
			FROM kb_sales_history_report_view AS shrv
			INNER JOIN [address] AS addr ON addr.id = shrv.customer_id
			INNER JOIN kb_table_customer_comclass_salesrep AS cccs 
				ON cccs.salesrep_id = shrv.salesrep_id_varchar
				AND cccs.commission_class_id = shrv.commission_class_id
				AND cccs.customer_id = shrv.customer_id
			INNER JOIN kb_table_sales_manager_values_all AS smva 
				ON smva.salesrep_id_varchar = @salesrep_id_varchar
				AND smva.sales_manager_value = cccs.sales_manager_value --dbo.kb_fn_get_sales_manager_value(NULL,shrv.salesrep_id_varchar,shrv.commission_class_id)
			WHERE shrv.salesrep_id_varchar <> @salesrep_id_varchar 
				AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
		)
	END
END 
ELSE 
BEGIN

	-- Create Table of this sales rep to run for Manufacturer
	IF (@grouping = 'manufacturer') 
	BEGIN
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
		(
			SELECT shrv.manufacturer_name AS catname,
				sales_price_home,
				invoice_date
			FROM kb_sales_history_report_view AS shrv
			LEFT JOIN [address] AS addr ON addr.id = shrv.customer_id
			WHERE 
				shrv.salesrep_id_varchar = @salesrep_id_varchar 
				AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
		)
	END

	-- Create Table of this sales rep to run for Customer
	IF (@grouping = 'customer')
	BEGIN
		INSERT INTO #psales (catname, sales_price_home, invoice_date) 
		(
			SELECT shrv.customer_name + ' (' + CONVERT(VARCHAR(19),shrv.customer_id ) 
					+ ') in ' +  addr.phys_city + ', ' + addr.phys_state AS catname,
				sales_price_home,
				invoice_date
			FROM kb_sales_history_report_view AS shrv
			LEFT JOIN [address] AS addr ON addr.id = shrv.customer_id
			WHERE 
				shrv.salesrep_id_varchar = @salesrep_id_varchar 
				AND shrv.invoice_date BETWEEN @lytd_start AND @ytd_end
		)
	END

	
END

CREATE CLUSTERED INDEX psales_date ON #psales (catname, invoice_date, sales_price_home);

SELECT catname AS [group]
	,SUM(CASE WHEN invoice_date BETWEEN @mtd_start AND @mtd_end THEN sales_price_home ELSE 0 END) AS sales_mtd
	,SUM(CASE WHEN invoice_date BETWEEN @lyfm_start AND @lyfm_end THEN sales_price_home ELSE 0 END) AS sales_lyfm
	,SUM(CASE WHEN invoice_date BETWEEN @ytd_start AND @ytd_end THEN sales_price_home ELSE 0 END) AS sales_ytd
	,SUM(CASE WHEN invoice_date BETWEEN @lytd_start AND @lytd_end THEN sales_price_home ELSE 0 END) AS sales_lytd
FROM #psales
GROUP BY catname
ORDER BY sales_mtd DESC
DROP TABLE #psales

END

