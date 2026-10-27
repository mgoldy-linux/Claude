CREATE PROCEDURE kb_proc_evaluate_salesrep_assignment (@customer_id DECIMAL(19,0))
AS
BEGIN

	/* 
		EXEC kb_proc_evaluate_salesrep_assignment  1008440
		FOR TESTING ONLY
		DECLARE @customer_id DECIMAL(19,0) = 1180618
	*/


	-- Create a customer/com class/salesrep lookup table
	CREATE TABLE #cccsr (
		company_id VARCHAR(8),
		customer_id DECIMAL(19,0),
		comclass_id VARCHAR(8),
		salesrep_id INT
	)
	INSERT INTO #cccsr (company_id, customer_id, comclass_id, salesrep_id) (
		SELECT company_id, customer_id, commission_class_id, 
			dbo.kb_fn_get_salesrep(company_id, customer_id, dbo.kb_fn_comclass_convert(commission_class_id)) AS salesrep_id
		FROM customer
		CROSS APPLY (SELECT commission_class_id, commission_class_desc FROM item_commission_class 
			WHERE delete_flag = 'N') AS comclass
		WHERE customer.customer_id = @customer_id
	)
	CREATE CLUSTERED INDEX idx_cccsr ON #cccsr (company_id, customer_id, comclass_id, salesrep_id)

	---- Update the value in the kb_table_customer_comclass_salesrep table
	--UPDATE kb_table_customer_comclass_salesrep
	--SET kb_table_customer_comclass_salesrep.salesrep_id = CONVERT(VARCHAR(16),#cccsr.salesrep_id)
	--FROM #cccsr
	--INNER JOIN kb_table_customer_comclass_salesrep 
	--	ON #cccsr.customer_id = kb_table_customer_comclass_salesrep.customer_id 
	--	AND #cccsr.comclass_id = kb_table_customer_comclass_salesrep.commission_class_id
	---- Ignore fallback house accounts that aren't actually assigned
	--INNER JOIN customer_salesrep ON customer_salesrep.customer_id = #cccsr.customer_id 
	--	AND customer_salesrep.salesrep_id = CONVERT(VARCHAR(16), #cccsr.salesrep_id) AND customer_salesrep.row_status_flag = 704
	--WHERE kb_table_customer_comclass_salesrep.salesrep_id <> CONVERT(VARCHAR(16),#cccsr.salesrep_id)

	DELETE FROM kb_table_customer_comclass_salesrep  
	WHERE customer_id = @customer_id

	INSERT INTO kb_table_customer_comclass_salesrep (customer_id, commission_class_id, salesrep_id, sales_manager_value)
	(
		SELECT #cccsr.customer_id, 
			#cccsr.comclass_id, 
			CONVERT(VARCHAR(16),#cccsr.salesrep_id), 
			dbo.kb_fn_get_sales_manager_value(#cccsr.salesrep_id, NULL, #cccsr.comclass_id)
		FROM #cccsr
		-- Ignore fallback house accounts that aren't actually assigned
		INNER JOIN customer_salesrep ON customer_salesrep.customer_id = #cccsr.customer_id 
			AND customer_salesrep.salesrep_id = CONVERT(VARCHAR(16), #cccsr.salesrep_id) AND customer_salesrep.row_status_flag = 704
		LEFT JOIN item_commission_class_ud AS iccu ON iccu.commission_class_id = #cccsr.comclass_id
		WHERE iccu.sample_flag <> 'Y'
	)

	/* 
		FOR TESTING ONLY
	SELECT * FROM #cccsr
	*/ 

	-- Create table for (1) and (2) to set the updated_salesrep_id and oe_salesrep_id values in the oe_line_ud table
	CREATE TABLE #kb_oe_salesreps (
		order_no VARCHAR(8),
		line_no DECIMAL(19,0),
		salesrep_id INT,
		prev_oe_salesrep_id INT,
		prev_updated_salesrep_id INT )
	INSERT INTO #kb_oe_salesreps (order_no, line_no, salesrep_id, prev_oe_salesrep_id, prev_updated_salesrep_id)
	(
		SELECT oe_hdr.order_no,	oe_line.line_no,
			cs.salesrep_id,
			oe_line_ud.oe_salesrep_id AS prev_oe_salesrep_id,
			oe_line_ud.updated_salesrep_id AS prev_updated_salesrep_id
		FROM oe_line
		LEFT JOIN oe_hdr ON oe_line.oe_hdr_uid = oe_hdr.oe_hdr_uid
		LEFT JOIN inv_mast ON inv_mast.inv_mast_uid = oe_line.inv_mast_uid
		LEFT JOIN oe_line_ud ON oe_line_ud.order_no = oe_line.order_no AND oe_line_ud.line_no = oe_line.line_no
		LEFT JOIN #cccsr AS cs ON cs.company_id = oe_hdr.company_id 
			AND cs.customer_id = oe_hdr.customer_id AND cs.comclass_id = inv_mast.commission_class_id
		WHERE oe_line.delete_flag = 'N' -- Omit deleted lines
			AND oe_hdr.customer_id = @customer_id
	)
	CREATE CLUSTERED INDEX idx_oe_sr ON #kb_oe_salesreps (salesrep_id, prev_oe_salesrep_id, prev_updated_salesrep_id)
	/* 
		FOR TESTING ONLY
	SELECT * FROM #kb_oe_salesreps 
	*/
	
	-- Remove table data that does not need to be changed for (1) or (2)
	DELETE FROM #kb_oe_salesreps 
	WHERE salesrep_id IS NULL -- there is no rep to change to
		OR (
			ISNULL(prev_updated_salesrep_id,'') = ISNULL(salesrep_id,'') -- the new and old reps match
			AND prev_oe_salesrep_id IS NOT NULL -- the order entry rep is set
		)
	/* 
		FOR TESTING ONLY
	SELECT * FROM #kb_oe_salesreps
	*/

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
		LEFT JOIN invoice_hdr ON invoice_line.invoice_no = invoice_hdr.invoice_no
		LEFT JOIN inv_mast ON inv_mast.inv_mast_uid = invoice_line.inv_mast_uid
		LEFT JOIN invoice_line_ud ON invoice_line_ud.invoice_no = invoice_line.invoice_no AND invoice_line_ud.line_no = invoice_line.line_no
		LEFT JOIN #cccsr AS cs ON cs.company_id = invoice_hdr.company_no AND cs.customer_id = invoice_hdr.customer_id AND cs.comclass_id = inv_mast.commission_class_id
		WHERE invoice_hdr.order_no IS NULL -- Show only the ones that have a null order number (cuts down on run time)
			AND invoice_hdr.customer_id = @customer_id
	)
	CREATE CLUSTERED INDEX idx_inv_sr ON #kb_inv_salesreps (salesrep_id, prev_updated_salesrep_id)
	/* 
		FOR TESTING ONLY
	SELECT * FROM #kb_inv_salesreps
	*/

	-- Remove table data that does not need to be changed for (3)
	DELETE FROM #kb_inv_salesreps WHERE salesrep_id IS NULL 
		OR ISNULL(prev_updated_salesrep_id,'') = ISNULL(salesrep_id,'') 
	/* 
		FOR TESTING ONLY
	SELECT * FROM #kb_inv_salesreps
	*/
	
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

	DROP TABLE #kb_inv_salesreps
	DROP TABLE #cccsr

END

