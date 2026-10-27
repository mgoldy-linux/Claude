CREATE VIEW bi_view_perm_customer_user
AS

-- Sales Reps
SELECT TOP 9999999999999999
	ps.customer_id,
	u.id AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
		c.customer_name,
		'%','%25'),
		'&','%26'),
		'/','%2F'),
		'\','%5C'),
		'‘','%60'),
		'''','%27'),
		'"','%22'),
		'!','%21'),
		'#','%23'),
		'$','%24'),
		--'(','%28'),
		--')','%29'),
		'*','%2A'),
		'?','%3F'),
		',','%2C'),
		':','%3A'),
		';','%3B'),
		'=','%3D'),
		'@','%40'),
		'[','%5B'),
		']','%5D')
		+ ' (' + c.customer_id_string + ')'
		AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
	
FROM (SELECT DISTINCT customer_id, salesrep_id FROM kb_table_customer_comclass_salesrep) AS ps
--INNER JOIN customer_salesrep AS cs ON cs.salesrep_id = CONVERT(VARCHAR(20),ps.salesrep_id) AND cs.row_status_flag = 704 
INNER JOIN kb_view_customer AS c ON ps.customer_id = c.customer_id
INNER JOIN kb_view_users AS u ON ps.salesrep_id = u.salesrep_id AND u.delete_flag = 'N' AND u.salesrep_id IS NOT NULL
UNION

-- Sales Managers
SELECT TOP 999999999999999
	c.customer_id,
	u.id AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
	c.customer_name,
	'%','%25'),
	'&','%26'),
	'/','%2F'),
	'\','%5C'),
	'‘','%60'),
	'''','%27'),
	'"','%22'),
	'!','%21'),
	'#','%23'),
	'$','%24'),
	--'(','%28'),
	--')','%29'),
	'*','%2A'),
	'?','%3F'),
	',','%2C'),
	':','%3A'),
	';','%3B'),
	'=','%3D'),
	'@','%40'),
	'[','%5B'),
	']','%5D')
	+ ' (' + c.customer_id_string + ')'
	AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
	
FROM (SELECT DISTINCT cccs.customer_id,
		smva.salesrep_id
	FROM kb_table_customer_comclass_salesrep AS cccs
	LEFT JOIN kb_table_sales_manager_values_all AS smva ON cccs.sales_manager_value = smva.sales_manager_value
	) AS ps
INNER JOIN kb_view_customer AS c ON ps.customer_id = c.customer_id
INNER JOIN kb_view_users AS u ON ps.salesrep_id = u.salesrep_id AND u.delete_flag = 'N' AND u.salesrep_id IS NOT NULL



-- Branch Managers
UNION 
SELECT TOP 999999999999
	ih.customer_id,
	cl.branch_manager AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
	c.customer_name,
	'%','%25'),
	'&','%26'),
	'/','%2F'),
	'\','%5C'),
	'‘','%60'),
	'''','%27'),
	'"','%22'),
	'!','%21'),
	'#','%23'),
	'$','%24'),
	--'(','%28'),
	--')','%29'),
	'*','%2A'),
	'?','%3F'),
	',','%2C'),
	':','%3A'),
	';','%3B'),
	'=','%3D'),
	'@','%40'),
	'[','%5B'),
	']','%5D')
	+ ' (' + c.customer_id_string + ')'
	AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
FROM invoice_hdr AS ih
INNER JOIN kb_view_customer AS c ON ih.customer_id = c.customer_id
LEFT OUTER JOIN oe_hdr ON ih.order_no = oe_hdr.order_no
INNER JOIN kb_table_ccs_locations AS cl ON cl.location_id = ISNULL(ih.sales_location_id, oe_hdr.location_id)
WHERE ih.invoice_date >= DateFromParts(Year(GetDate())-1,1,1)

-- Regional Branch Manager
UNION 
SELECT TOP 999999999999
	ih.customer_id,
	cl.regional_manager AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
	c.customer_name,
	'%','%25'),
	'&','%26'),
	'/','%2F'),
	'\','%5C'),
	'‘','%60'),
	'''','%27'),
	'"','%22'),
	'!','%21'),
	'#','%23'),
	'$','%24'),
	--'(','%28'),
	--')','%29'),
	'*','%2A'),
	'?','%3F'),
	',','%2C'),
	':','%3A'),
	';','%3B'),
	'=','%3D'),
	'@','%40'),
	'[','%5B'),
	']','%5D')
	+ ' (' + c.customer_id_string + ')'
	AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
FROM invoice_hdr AS ih
INNER JOIN kb_view_customer AS c ON ih.customer_id = c.customer_id
LEFT OUTER JOIN oe_hdr ON ih.order_no = oe_hdr.order_no
INNER JOIN kb_table_ccs_locations AS cl ON cl.location_id = ISNULL(ih.sales_location_id, oe_hdr.location_id) AND cl.regional_manager IS NOT NULL
WHERE ih.invoice_date >= DateFromParts(Year(GetDate())-1,1,1)


UNION
-- ITDEPT demo user
SELECT TOP 999999999999999
	ps.customer_id,
	'POWERBIDEMO' AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
		c.customer_name,
		'%','%25'),
		'&','%26'),
		'/','%2F'),
		'\','%5C'),
		'‘','%60'),
		'''','%27'),
		'"','%22'),
		'!','%21'),
		'#','%23'),
		'$','%24'),
		--'(','%28'),
		--')','%29'),
		'*','%2A'),
		'?','%3F'),
		',','%2C'),
		':','%3A'),
		';','%3B'),
		'=','%3D'),
		'@','%40'),
		'[','%5B'),
		']','%5D')
		+ ' (' + c.customer_id_string + ')'
		AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
	
FROM (SELECT DISTINCT customer_id, salesrep_id FROM kb_table_customer_comclass_salesrep) AS ps
--INNER JOIN customer_salesrep AS cs ON cs.salesrep_id = CONVERT(VARCHAR(20),ps.salesrep_id) AND cs.row_status_flag = 704 
INNER JOIN kb_view_customer AS c ON ps.customer_id = c.customer_id
INNER JOIN kb_view_users AS u ON ps.salesrep_id = u.salesrep_id AND u.delete_flag = 'N' AND u.salesrep_id IS NOT NULL
WHERE ps.salesrep_id IN ('1017','1064','1039','1052','1030','1057','1092')



UNION
-- Joe Winckowski
SELECT TOP 999999999999999
	ps.customer_id,
	'JWINCKOWSKI' AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
		c.customer_name,
		'%','%25'),
		'&','%26'),
		'/','%2F'),
		'\','%5C'),
		'‘','%60'),
		'''','%27'),
		'"','%22'),
		'!','%21'),
		'#','%23'),
		'$','%24'),
		--'(','%28'),
		--')','%29'),
		'*','%2A'),
		'?','%3F'),
		',','%2C'),
		':','%3A'),
		';','%3B'),
		'=','%3D'),
		'@','%40'),
		'[','%5B'),
		']','%5D')
		+ ' (' + c.customer_id_string + ')'
		AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
	
FROM (SELECT DISTINCT customer_id, salesrep_id FROM kb_table_customer_comclass_salesrep) AS ps
--INNER JOIN customer_salesrep AS cs ON cs.salesrep_id = CONVERT(VARCHAR(20),ps.salesrep_id) AND cs.row_status_flag = 704 
INNER JOIN kb_view_customer AS c ON ps.customer_id = c.customer_id
INNER JOIN kb_view_users AS u ON ps.salesrep_id = u.salesrep_id AND u.delete_flag = 'N' AND u.salesrep_id IS NOT NULL
WHERE ps.salesrep_id IN ('1025','1016','1015','1036','1005','1047','1022','1054','1092','1052','8827','1050','1039','21563','1035','1055','10071','1051','1064',
	'1045','8826','1004','1011','1070','1017','1018','1024','1027')


UNION
-- Maria Lammert
SELECT TOP 999999999999999
	ps.customer_id,
	'MLAMMERT' AS [User ID],
	c.customer_name,
	REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
		REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(--REPLACE(REPLACE(
		c.customer_name,
		'%','%25'),
		'&','%26'),
		'/','%2F'),
		'\','%5C'),
		'‘','%60'),
		'''','%27'),
		'"','%22'),
		'!','%21'),
		'#','%23'),
		'$','%24'),
		--'(','%28'),
		--')','%29'),
		'*','%2A'),
		'?','%3F'),
		',','%2C'),
		':','%3A'),
		';','%3B'),
		'=','%3D'),
		'@','%40'),
		'[','%5B'),
		']','%5D')
		+ ' (' + c.customer_id_string + ')'
		AS [Customer Name Escaped],
	c.customer_name + ' (' + c.customer_id_string + ')' AS [Customer Name]
	
FROM (SELECT DISTINCT customer_id, salesrep_id FROM kb_table_customer_comclass_salesrep) AS ps
--INNER JOIN customer_salesrep AS cs ON cs.salesrep_id = CONVERT(VARCHAR(20),ps.salesrep_id) AND cs.row_status_flag = 704 
INNER JOIN kb_view_customer AS c ON ps.customer_id = c.customer_id
INNER JOIN kb_view_users AS u ON ps.salesrep_id = u.salesrep_id AND u.delete_flag = 'N' AND u.salesrep_id IS NOT NULL
WHERE ps.salesrep_id IN ('1037','8830','1034','1033','1062','1065','1066')


ORDER BY customer_id, [User ID]



