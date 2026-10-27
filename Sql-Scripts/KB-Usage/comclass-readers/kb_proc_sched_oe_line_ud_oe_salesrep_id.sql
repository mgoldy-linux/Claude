CREATE PROC kb_proc_sched_oe_line_ud_oe_salesrep_id
AS
BEGIN

	-- Create placeholder table for changes to make
    CREATE TABLE #kb_t_oe_salesreps (
		order_no VARCHAR(8),
		line_no DECIMAL(19,0),
		salesrep_id INT)

	-- Determine which lines to set and who the salesrep is for each line
    INSERT INTO #kb_t_oe_salesreps (order_no, line_no, salesrep_id)
    (
        SELECT oe_line.order_no,	
			oe_line.line_no,
            CONVERT(INT,cs.salesrep_id) AS salesrep_id
		FROM oe_line
		INNER JOIN oe_hdr ON oe_line.order_no = oe_hdr.order_no
		INNER JOIN inv_mast ON inv_mast.inv_mast_uid = oe_line.inv_mast_uid
		LEFT JOIN kb_table_customer_comclass_salesrep AS cs 
            ON cs.customer_id = oe_hdr.customer_id 
			AND cs.commission_class_id = dbo.kb_fn_comclass_convert(inv_mast.commission_class_id)
		LEFT JOIN oe_line_ud 
			ON oe_line.order_no = oe_line_ud.order_no 
			AND oe_line.line_no = oe_line_ud.line_no

		WHERE oe_line.date_created > CAST(GetDate() AS DATE) -- Order line created today
			AND oe_hdr.completed <> 'T' -- Order is not currently being edited
			AND oe_line_ud.oe_salesrep_id IS NULL -- Salesrep hasn't been assigned already
			AND cs.salesrep_id IS NOT NULL -- Salesrep to assign exists
    )

	-- Update oe_line_ud when it exists
    UPDATE oe_line_ud
	SET oe_line_ud.oe_salesrep_id = #kb_t_oe_salesreps.salesrep_id
	FROM #kb_t_oe_salesreps
	INNER JOIN oe_line_ud WITH(NOLOCK) 
		ON oe_line_ud.order_no = #kb_t_oe_salesreps.order_no
		AND oe_line_ud.line_no = #kb_t_oe_salesreps.line_no
	WHERE oe_line_ud.oe_salesrep_id IS NULL -- The oe salesrep id hasn't been set yet

    -- Insert into oe_line_ud when it doesn't have an entry yet
    INSERT INTO oe_line_ud (order_no, line_no, oe_salesrep_id, date_created, created_by, date_last_modified, last_maintained_by)
	SELECT #kb_t_oe_salesreps.order_no,
		#kb_t_oe_salesreps.line_no,
		#kb_t_oe_salesreps.salesrep_id,
		GetDate(),
		SUSER_SNAME(),
		GetDate(),
		SUSER_SNAME()
	FROM #kb_t_oe_salesreps
	LEFT JOIN oe_line_ud WITH(NOLOCK)
		ON oe_line_ud.order_no = #kb_t_oe_salesreps.order_no
		AND oe_line_ud.line_no = #kb_t_oe_salesreps.line_no
	WHERE oe_line_ud.oe_line_ud_uid IS NULL -- An oe_line_ud entry doesn't exist for this order line already
	   
	-- Clean up
	DROP TABLE #kb_t_oe_salesreps

END

