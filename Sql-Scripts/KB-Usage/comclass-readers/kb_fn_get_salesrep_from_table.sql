
CREATE FUNCTION kb_fn_get_salesrep_from_table (
	@custid AS DECIMAL(19,0),
	@comclass AS VARCHAR(8)
)
RETURNS INT
AS
BEGIN
----------------------- 
-- Created by Karen Benish
-- April 12, 2023
-- Returns the sales rep using the overnight procedure's table - faster than calculating it live
--
-- 01/01/2025: Updated to use the primary commission class in item_commission_class_ud, call the kb_fn_get_salesrep function
--	since it's just grabbing the sales rep from the IIS table now anyway
----------------------- 

	DECLARE @salesrep_no INT
	
	-- Convert commission class to its non-sample counterpart
	SET @comclass = (SELECT primary_commission_class FROM item_commission_class_ud WHERE commission_class_id = @comclass)

	-- Call the other function, since that uses the asi_table_customer_comclass_salesrep table now
	-- If this procedure retuns null
	SET @salesrep_no = ISNULL((SELECT dbo.kb_fn_get_salesrep('1', @custid, @comclass)), 1090)

	RETURN @salesrep_no

	-- -- Convert commission class to its non-sample counterpart
	-- SET @comclass = dbo.kb_fn_comclass_convert(@comclass)

	-- -- We can assume that for each customer/comclass combination, there will either be one rep or no reps.
	
	-- -- Search for any match of Cust/Comclass
	-- SET @salesrep_no = (
	-- 	SELECT CONVERT(INT,salesrep_id)
	-- 	FROM kb_table_customer_comclass_salesrep
	-- 	WHERE commission_class_id = @comclass AND customer_id = @custid 
	-- ) 

	-- IF (@salesrep_no IS NULL) 
	-- 	-- Use a house account
	-- 	BEGIN
	-- 		-- There is no salesrep for this company/customer/comclass combination
	-- 		-- 1041 is flooring house account; 1042 is laminate house account; 7913 is CCS house account
	-- 		DECLARE @division2 AS VARCHAR(25) = (
	-- 			SELECT division FROM item_commission_class_ud 
	-- 			WHERE commission_class_id = @comclass
	-- 		)
	-- 		SET @salesrep_no = CASE @division2 -- House sales rep
	-- 			WHEN 'Flooring' THEN 1041
	-- 			WHEN 'Board' THEN 1042
	-- 			WHEN 'Surfacing' THEN 1042
	-- 			WHEN 'Pad' THEN 7913
	-- 			WHEN 'Supplies' THEN 7913
	-- 			ELSE NULL
	-- 		END
	-- 	END
	-- RETURN @salesrep_no
END

