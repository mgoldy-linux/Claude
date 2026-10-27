CREATE PROCEDURE kb_proc_evaluate_salesrep_assignments
AS
BEGIN

	-- Verify which item commission classes should be active
	--UPDATE item_commission_class 
	--SET item_commission_class.delete_flag = 'Y'
	--WHERE item_commission_class.delete_flag = 'N' AND 
	--	(SELECT COUNT(*) FROM inv_mast AS im WHERE im.delete_flag = 'N' 
	--		AND im.commission_class_id = item_commission_class.commission_class_id) = 0

	-- Create a customer/com class/salesrep lookup table
	CREATE TABLE #cccsr (
		company_id VARCHAR(8),
		customer_id DECIMAL(19,0),
		comclass_id VARCHAR(8),
		salesrep_id INT
	)
	INSERT INTO #cccsr (company_id, customer_id, comclass_id, salesrep_id) 
	(
		SELECT company_id, customer_id, comclass.commission_class_id, 
    --			dbo.kb_fn_get_salesrep(company_id, customer_id, dbo.kb_fn_comclass_convert(commission_class_id)) AS salesrep_id
            -- Using the primary commission class so that the sample bags are converted to their primary bags (bag1sam becomes bag1)
            dbo.kb_fn_get_salesrep(company_id, customer_id, iccu.primary_commission_class) AS salesrep_id
		FROM customer
		CROSS APPLY (SELECT commission_class_id, commission_class_desc FROM item_commission_class 
			WHERE delete_flag = 'N') AS comclass
        LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = comclass.commission_class_id
	)
	CREATE CLUSTERED INDEX idx_cccsr ON #cccsr (company_id, customer_id, comclass_id, salesrep_id)
	--SELECT * FROM #cccsr is about 435,270 rows as of 2/2019

	-- UPDATE kb_table_customer_comclass_salesrep SO THAT WE CAN BETTER MAKE SALES MANAGER ASSIGNMENTS TO CUSTOMERS
	-- Added 07-13-2020
	TRUNCATE TABLE kb_table_customer_comclass_salesrep
	INSERT INTO kb_table_customer_comclass_salesrep (customer_id, commission_class_id, salesrep_id, sales_manager_value)
	(
		SELECT #cccsr.customer_id, 
			#cccsr.comclass_id, 
			CONVERT(VARCHAR(16),#cccsr.salesrep_id),
			dbo.kb_fn_get_sales_manager_value(#cccsr.salesrep_id, NULL, #cccsr.comclass_id) AS smv 
		FROM #cccsr
		LEFT JOIN customer_salesrep 
			ON customer_salesrep.customer_id = #cccsr.customer_id 
			AND customer_salesrep.salesrep_id = CONVERT(VARCHAR(16),#cccsr.salesrep_id) 
			AND customer_salesrep.row_status_flag = 704
		LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = #cccsr.comclass_id
		-- Omit sample commission classes since those are the same as their primaries anyway
		WHERE iccu.sample_flag <> 'Y'
		    -- Omit fallback house accounts that aren't actually assigned to the customer
            AND (customer_salesrep.salesrep_id IS NOT NULL OR #cccsr.salesrep_id NOT IN (7913,1041,1042))
	)

	-- Create table for (1) and (2) to set the updated_salesrep_id and oe_salesrep_id values in the oe_line_ud table
	CREATE TABLE #kb_oe_salesreps (
		order_no VARCHAR(8),
		line_no DECIMAL(19,0),
		salesrep_id INT,
		prev_oe_salesrep_id INT,
		prev_updated_salesrep_id INT )
	INSERT INTO #kb_oe_salesreps (order_no, line_no, salesrep_id, prev_oe_salesrep_id, prev_updated_salesrep_id)
	(
		SELECT oe_hdr.order_no,	
			oe_line.line_no,
			cs.salesrep_id,
			oe_line_ud.oe_salesrep_id AS prev_oe_salesrep_id,
			oe_line_ud.updated_salesrep_id AS prev_updated_salesrep_id
		FROM oe_line
		INNER JOIN oe_hdr ON oe_line.oe_hdr_uid = oe_hdr.oe_hdr_uid
		INNER JOIN inv_mast ON inv_mast.inv_mast_uid = oe_line.inv_mast_uid
		LEFT JOIN oe_line_ud ON oe_line_ud.order_no = oe_line.order_no AND oe_line_ud.line_no = oe_line.line_no
		LEFT JOIN #cccsr AS cs ON cs.company_id = oe_hdr.company_id 
			AND cs.customer_id = oe_hdr.customer_id 
			AND cs.comclass_id = inv_mast.commission_class_id
		WHERE oe_line.delete_flag = 'N' -- Omit deleted lines
	)
	CREATE CLUSTERED INDEX idx_oe_sr ON #kb_oe_salesreps (salesrep_id, prev_oe_salesrep_id, prev_updated_salesrep_id)
	-- SELECT * FROM #kb_oe_salesreps is about 828,591 rows as of 2/2019
	
	-- Remove table data that does not need to be changed for (1) or (2)
	DELETE FROM #kb_oe_salesreps 
	WHERE salesrep_id IS NULL -- there is no rep to change to
		OR (
			ISNULL(prev_updated_salesrep_id,'') = ISNULL(salesrep_id,'') -- the new and old reps match
			AND prev_oe_salesrep_id IS NOT NULL -- the order entry rep is set
		)
	-- SELECT * FROM #kb_oe_salesreps was 826,863 for test on 2/2019
	
	DROP INDEX #kb_oe_salesreps.idx_oe_sr 
	CREATE CLUSTERED INDEX idx_oel_sr ON #kb_oe_salesreps (order_no, line_no, salesrep_id)

	-- Create table for (3) to set the updated_salesrep_id value in the invoice_line_ud table
	CREATE TABLE #kb_inv_salesreps (
		invoice_no VARCHAR(10), -- because CCS has letters in their invoice numbers
		line_no DECIMAL(19,0),
		salesrep_id INT,
		prev_updated_salesrep_id INT )
	INSERT INTO #kb_inv_salesreps (invoice_no, line_no, salesrep_id, prev_updated_salesrep_id)
	(
		SELECT invoice_hdr.invoice_no,
			invoice_line.line_no,
	--		dbo.kb_fn_get_salesrep(invoice_hdr.company_no, invoice_hdr.customer_id, dbo.kb_fn_comclass_convert(inv_mast.commission_class_id)) AS salesrep_id,
			cs.salesrep_id,
			invoice_line_ud.updated_salesrep_id AS prev_updated_salesrep_id
		FROM invoice_line
		INNER JOIN invoice_hdr ON invoice_line.invoice_no = invoice_hdr.invoice_no
		INNER JOIN inv_mast ON inv_mast.inv_mast_uid = invoice_line.inv_mast_uid
		LEFT JOIN invoice_line_ud ON invoice_line_ud.invoice_no = invoice_line.invoice_no AND invoice_line_ud.line_no = invoice_line.line_no
		LEFT JOIN #cccsr AS cs ON cs.company_id = invoice_hdr.company_no AND cs.customer_id = invoice_hdr.customer_id AND cs.comclass_id = inv_mast.commission_class_id
		WHERE invoice_hdr.order_no IS NULL -- Show only the ones that have a null order number (cuts down on run time)
	)
	CREATE CLUSTERED INDEX idx_inv_sr ON #kb_inv_salesreps (salesrep_id, prev_updated_salesrep_id)
	-- SELECT * FROM #kb_inv_salesreps was 953,257 as of 2/2019

	-- Remove table data that does not need to be changed for (3)
	DELETE FROM #kb_inv_salesreps WHERE salesrep_id IS NULL 
		OR ISNULL(prev_updated_salesrep_id,'') = ISNULL(salesrep_id,'') 
	-- SELECT * FROM #kb_inv_salesreps was 950,917 for test 2/2019
	
	DROP INDEX #kb_inv_salesreps.idx_inv_sr
	CREATE CLUSTERED INDEX idx_il_sr ON #kb_inv_salesreps (invoice_no, line_no, salesrep_id)
	
	-- Evaluate (1)
		-- (a) Find the ones that should be updated in the oe_line_ud table (instead of inserted)
		UPDATE oe_line_ud
		SET oe_line_ud.oe_salesrep_id = #kb_oe_salesreps.salesrep_id,
			oe_line_ud.date_last_modified = GetDate(),
			oe_line_ud.last_maintained_by = 'AHI\kbenish'
		FROM #kb_oe_salesreps
		INNER JOIN oe_line_ud WITH(NOLOCK) 
			ON oe_line_ud.order_no = #kb_oe_salesreps.order_no
			AND oe_line_ud.line_no = #kb_oe_salesreps.line_no
		WHERE oe_line_ud.oe_salesrep_id IS NULL
		-- was 0 for test 2/2019

		-- (b) Find the ones that should be inserted into the oe_line_ud table (instead of updated)
		INSERT INTO oe_line_ud (order_no, line_no, oe_salesrep_id, date_created, created_by, date_last_modified, last_maintained_by)
		SELECT #kb_oe_salesreps.order_no,
			#kb_oe_salesreps.line_no,
			#kb_oe_salesreps.salesrep_id,
			GetDate(),
			'AHI\kbenish',
			GetDate(),
			'AHI\kbenish'
		FROM #kb_oe_salesreps
		LEFT JOIN oe_line_ud WITH(NOLOCK)
			ON oe_line_ud.order_no = #kb_oe_salesreps.order_no
			AND oe_line_ud.line_no = #kb_oe_salesreps.line_no
		WHERE oe_line_ud.oe_line_ud_uid IS NULL 
		-- was 0 for test 2/2019

	-- Evaluate (2)
		-- (a) Find the ones that should be updated in the oe_line_ud table (instead of inserted)
		UPDATE oe_line_ud
		SET oe_line_ud.updated_salesrep_id = #kb_oe_salesreps.salesrep_id,
			oe_line_ud.date_last_modified = GetDate(),
			oe_line_ud.last_maintained_by = 'AHI\kbenish'
		FROM #kb_oe_salesreps
		INNER JOIN oe_line_ud WITH(NOLOCK)
			ON oe_line_ud.order_no = #kb_oe_salesreps.order_no
			AND oe_line_ud.line_no = #kb_oe_salesreps.line_no
		WHERE #kb_oe_salesreps.salesrep_id <> ISNULL(#kb_oe_salesreps.prev_updated_salesrep_id,'')
		-- was 1,728 for test 2/2019

		-- (b) There really should be no inserts into the oe_line_ud table here, even with the INNER JOIN, because
		-- any missing oe_line_uds would have been found in the previous 1b step.  Don't waste time/resources looking for them.

	DROP TABLE #kb_oe_salesreps
	
	-- Evaluate (3)
		-- (a) Find the ones that should be updated in the invoice_line_ud table (instead of inserted); do this first
		UPDATE invoice_line_ud
		SET invoice_line_ud.updated_salesrep_id = #kb_inv_salesreps.salesrep_id,
			invoice_line_ud.date_last_modified = GetDate(),
			invoice_line_ud.last_maintained_by = 'AHI\kbenish'
		FROM #kb_inv_salesreps
		INNER JOIN invoice_line_ud WITH(NOLOCK)
			ON invoice_line_ud.invoice_no = #kb_inv_salesreps.invoice_no
			AND invoice_line_ud.line_no = #kb_inv_salesreps.line_no
		-- already removes updated_salesrep_id matches and NULL calculated salesrep_ids in the DELETE FROM statement
		-- was 2,340 for test 2/2019

		-- (b) Find the ones that should be inserted into the invoice_line_ud table (instead of updated)
		INSERT INTO invoice_line_ud (invoice_no, line_no, updated_salesrep_id, date_created, created_by, date_last_modified, last_maintained_by)
		SELECT #kb_inv_salesreps.invoice_no,
			#kb_inv_salesreps.line_no,
			#kb_inv_salesreps.salesrep_id,
			GetDate(),
			'AHI\kbenish',
			GetDate(),
			'AHI\kbenish'
		FROM #kb_inv_salesreps
		LEFT JOIN invoice_line_ud WITH(NOLOCK)
			ON invoice_line_ud.invoice_no = #kb_inv_salesreps.invoice_no
			AND invoice_line_ud.line_no = #kb_inv_salesreps.line_no
		WHERE invoice_line_ud.invoice_line_ud_uid IS NULL
		-- already removes updated_salesrep_id matches and NULL calculated salesrep_ids in the DELETE FROM statement
		-- was 0 for test 2/2019


	-- UPDATE kb_table_salesrep_commission_classes SO THAT WE KNOW IF A REP IS EVER PAID FOR A PARTICULAR COMMISSION CLASS, WHILE WE HAVE THAT DATA IN MEMORY
	-- Added 07-10-2020
	UPDATE kb_table_salesrep_commission_classes
	SET has_ever = 'N'

	UPDATE kb_table_salesrep_commission_classes
	SET kb_table_salesrep_commission_classes.has_ever = CASE WHEN iccu.sample_flag = 'Y' THEN NULL ELSE 'Y' END
		,has_customer_count = CASE WHEN iccu.sample_flag = 'Y' THEN NULL ELSE reps_paid_comclasses.cust_count END
	FROM (
		SELECT #cccsr.salesrep_id, #cccsr.comclass_id, COUNT(*) AS cust_count 
		FROM #cccsr 
		INNER JOIN kb_view_customer AS c ON c.customer_id = #cccsr.customer_id AND c.closed = 'N' AND c.delete_flag = 'N'
		GROUP BY #cccsr.salesrep_id, #cccsr.comclass_id
		) AS reps_paid_comclasses
	INNER JOIN kb_table_salesrep_commission_classes ON kb_table_salesrep_commission_classes.salesrep_id = reps_paid_comclasses.salesrep_id
		AND kb_table_salesrep_commission_classes.commission_class_id = reps_paid_comclasses.comclass_id 
	LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = kb_table_salesrep_commission_classes.commission_class_id
	

	DROP TABLE #kb_inv_salesreps
	DROP TABLE #cccsr

END

