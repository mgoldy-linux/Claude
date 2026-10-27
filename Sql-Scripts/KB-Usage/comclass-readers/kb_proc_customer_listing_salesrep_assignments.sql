CREATE PROCEDURE kb_proc_customer_listing_salesrep_assignments (
		@customer_list AS [kb_TableTypeCustomers] READONLY,
		@include_closed AS TINYINT = 0,
		@include_no_mail AS TINYINT = 1,
		@rep_names_or_numbers AS VARCHAR(7) = 'names',
		@run_live AS TINYINT = 0
	)
AS
----------------------- 
-- Created by Karen Benish
-- August 15, 2024
-- Shows the salesrep assignments by commission class or summarized by division 
-- 08/20/2024: Changed temp table name from #c to #clsa to make it more unique; was having trouble with SSRSing this. 
--	Added a drop to temp table at the end that was missing
----------------------- 
BEGIN
	
	DECLARE @cust_count AS INTEGER = (SELECT COUNT(*) FROM @customer_list)
	
	IF (@cust_count = 0)
		RETURN;
	
	-- Require that listings of over 500 customers are run against the cached table
	IF (@cust_count > 500)
		SET @run_live = 0;

	CREATE TABLE #clsa (customer_id DECIMAL(19,0), flooring_rep VARCHAR(256), padding_rep VARCHAR(256), supplies_rep VARCHAR(256), surfacing_rep VARCHAR(256)
		,flooring_rep_bag1 VARCHAR(256)
		,flooring_rep_bag2 VARCHAR(256)
		,flooring_rep_bag3 VARCHAR(256)
		,surfacing_rep_1 VARCHAR(256)
		,surfacing_rep_2 VARCHAR(256)) 
	
	INSERT INTO #clsa (customer_id)
	(
		SELECT c.customer_id
		FROM kb_view_customer AS c
		INNER JOIN @customer_list AS cl ON c.customer_id = cl.customer_id 
		WHERE (@include_closed = 1 OR c.closed = 'N')
			AND (@include_no_mail = 1 OR c.opt_out_of_paper_mail = 'N')
			AND c.customer_type_cd = 1203 -- Omit prospects
	)

	IF (@run_live = 1)
	BEGIN
		---- *********
		---- USING THE LIVE CALCULATION

		UPDATE #clsa 
		SET flooring_rep = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
			,flooring_rep_bag1 = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'BAG1') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa 
		SET flooring_rep_bag2 = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'BAG2') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa 
		SET flooring_rep_bag3 = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'BAG3') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa
		SET flooring_rep = ISNULL(flooring_rep,'') +
			CASE WHEN flooring_rep <> flooring_rep_bag2 THEN ', ' + ISNULL(flooring_rep_bag2,'null') ELSE '' END +
			CASE WHEN flooring_rep <> flooring_rep_bag3 AND flooring_rep_bag2 <> flooring_rep_bag3 THEN ', ' + ISNULL(flooring_rep_bag3,'null') ELSE '' END
		WHERE flooring_rep <> flooring_rep_bag2
			OR flooring_rep <> flooring_rep_bag3
			OR flooring_rep_bag2 <> flooring_rep_bag3


		UPDATE #clsa 
		SET padding_rep = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'PADDING') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa 
		SET supplies_rep = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'SUPPLIES') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704


		UPDATE #clsa 
		SET surfacing_rep = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END,
			surfacing_rep_1 = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'BOARD') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa 
		SET surfacing_rep_2 = CASE @rep_names_or_numbers 
			WHEN 'numbers' THEN 
				CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END
			ELSE 
				rep.salesrep_name + ' (' + CASE WHEN cs.salesrep_id IS NULL THEN 'null' ELSE rep.salesrep_id_varchar END + ')' 
			END
		FROM #clsa
		LEFT JOIN kb_view_salesrep AS rep ON dbo.kb_fn_get_salesrep('1', #clsa.customer_id, 'LAMINATE') = rep.salesrep_id
		LEFT JOIN customer_salesrep AS cs ON cs.customer_id = #clsa.customer_id AND cs.salesrep_id = rep.salesrep_id AND cs.row_status_flag = 704

		UPDATE #clsa
		SET surfacing_rep = surfacing_rep + ', ' + surfacing_rep_2
		WHERE surfacing_rep <> surfacing_rep_2
	END

	ELSE
	BEGIN
		-- *********
		--	USING THE OVERNIGHT CACHE TABLE, WHICH IS FASTER
		-- Flooring
		UPDATE #clsa 
		SET flooring_rep = NULL,
			flooring_rep_bag1 = NULL

		UPDATE #clsa 
		SET flooring_rep =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
			,flooring_rep_bag1 = CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'BAG1'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET flooring_rep = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Flooring (null)' END
			,flooring_rep_bag1 = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Flooring (null)' END
		WHERE flooring_rep IS NULL

		UPDATE #clsa 
		SET flooring_rep_bag2 =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'BAG2'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET flooring_rep_bag2 = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Flooring (null)' END 
		WHERE flooring_rep_bag2 IS NULL

		UPDATE #clsa 
		SET flooring_rep_bag3 =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'BAG3'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET flooring_rep_bag3 = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Flooring (null)' END 
		WHERE flooring_rep_bag3 IS NULL

		UPDATE #clsa
		SET flooring_rep = ISNULL(flooring_rep,'') +
			CASE WHEN flooring_rep <> flooring_rep_bag2 THEN ', ' + ISNULL(flooring_rep_bag2,'null') ELSE '' END +
			CASE WHEN flooring_rep <> flooring_rep_bag3 AND flooring_rep_bag2 <> flooring_rep_bag3 THEN ', ' + ISNULL(flooring_rep_bag3,'null') ELSE '' END
		WHERE flooring_rep <> flooring_rep_bag2
			OR flooring_rep <> flooring_rep_bag3
			OR flooring_rep_bag2 <> flooring_rep_bag3


		-- Padding
		UPDATE #clsa 
		SET padding_rep =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'PADDING'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET padding_rep = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Supplies (null)' END 
		WHERE padding_rep IS NULL

		-- Supplies
		UPDATE #clsa 
		SET supplies_rep =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'SUPPLIES'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET supplies_rep = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Supplies (null)' END 
		WHERE supplies_rep IS NULL

		-- Surfacing 
		UPDATE #clsa 
		SET surfacing_rep = NULL,
			surfacing_rep_1 = NULL

		UPDATE #clsa 
		SET surfacing_rep =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
			,surfacing_rep_1 = CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'BOARD'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET surfacing_rep = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Surfacing (null)' END 
			,surfacing_rep_1 = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Surfacing (null)' END 
		WHERE surfacing_rep IS NULL

		UPDATE #clsa 
		SET surfacing_rep_2 =  CASE @rep_names_or_numbers WHEN 'numbers' THEN kb_view_salesrep.salesrep_id_varchar ELSE kb_view_salesrep.salesrep_name + ' (' + kb_view_salesrep.salesrep_id_varchar + ')' END
		FROM #clsa 
		INNER JOIN kb_table_customer_comclass_salesrep AS cccst ON cccst.customer_id = #clsa.customer_id AND cccst.commission_class_id = 'LAMINATE'
		LEFT JOIN kb_view_salesrep ON cccst.salesrep_id = kb_view_salesrep.salesrep_id_varchar

		UPDATE #clsa
		SET surfacing_rep_2 = CASE @rep_names_or_numbers WHEN 'numbers' THEN 'null' ELSE 'All Surfaces House Surfacing (null)' END 
		WHERE surfacing_rep_2 IS NULL

		UPDATE #clsa
		SET surfacing_rep = surfacing_rep + ', ' + surfacing_rep_2
		WHERE surfacing_rep <> surfacing_rep_2
	END

	
	---------------------------
	-- Add names and addresses to the temp table, then display

	SELECT 
		c.customer_id
		,c.customer_name
		,phys_address1
			+ CASE ISNULL(phys_address2,'') WHEN '' THEN '' ELSE ' ' + phys_address2 END + 
			+ CASE ISNULL(phys_address3,'') WHEN '' THEN '' ELSE ' ' + phys_address3 END 
			AS phys_address
		,phys_city
		,phys_state
		,phys_postal_code AS phys_zip 
	
		,mail_address1
			+ CASE ISNULL(mail_address2,'') WHEN '' THEN '' ELSE ' ' + mail_address2 END + 
			+ CASE ISNULL(mail_address3,'') WHEN '' THEN '' ELSE ' ' + mail_address3 END 
			AS mail_address
		,mail_city
		,mail_state
		,mail_postal_code AS mail_zip 
		,c.central_phone_number

		,sales_region.territory_desc AS sales_region
		,c.customer_class_1
		,c.customer_class_3
		-- By Division
		,tempc.flooring_rep
		,tempc.padding_rep
		,tempc.supplies_rep
		,tempc.surfacing_rep
		-- By Commission Class/Bag
		,tempc.flooring_rep_bag1
		,tempc.flooring_rep_bag2
		,tempc.flooring_rep_bag3
		-- This causes issues for SSRS because they have the same column name as above
		--,tempc.padding_rep
		--,tempc.supplies_rep
		,tempc.surfacing_rep_1 AS surfacing_rep_board
		,tempc.surfacing_rep_2 AS surfacing_rep_laminate

	

	FROM #clsa AS tempc
	INNER JOIN kb_view_customer AS c ON tempc.customer_id = c.customer_id
	OUTER APPLY (SELECT TOP 1 territory_desc
		FROM kb_view_customer_x_territory
		WHERE territory_grp_id = 'SALESREGION'
			AND kb_view_customer_x_territory.customer_id = tempc.customer_id) AS sales_region

	WHERE 
		c.customer_type_cd = 1203 -- Omit prospects
		--AND (@include_closed = 1 OR c.closed = 'N')
		--AND (@include_no_mail = 1 OR c.opt_out_of_paper_mail = 'N')

	ORDER BY c.customer_name ASC

	RETURN
END




