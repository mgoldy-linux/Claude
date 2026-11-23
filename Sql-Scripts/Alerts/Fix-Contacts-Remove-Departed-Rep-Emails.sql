-- Fix-Contacts-Remove-Departed-Rep-Emails.sql
-- 2026-11-23, MG. Follow-up to SA 59679 / Fix-Contact-1063-Remove-Departed-Rep-Email.sql.
--
-- CAUSE. p21_view_alert_oe_OrderEntry derives <primary_salesrep_email> from
-- contacts.email_address (via oe_hdr_salesrep primary rep). These rep contacts still carry
-- the email of a login that is now delete_flag = 'Y', so alerts go to dead mailboxes.
-- Source: DW check 2026-11-23 (rep contacts whose email matches a deleted user and
-- no active user). The 13 with orders in the last 90 days alone cover ~12,000 orders.
--
-- FIX. NULL the email on 21 explicit contact ids (1063 was already done in SA 59679).
-- NULL is the existing convention for placeholder/house reps: p21_fn_validate_email_address
-- returns '<email_not_found/>', which the alert SPs already handle.
--
-- SAFETY.
--   * Explicit id list (not a rule) so nothing outside it can change.
--   * Each row is re-validated at run time: email unchanged since the DW check, a
--     matching user with delete_flag = 'Y' exists, and NO active user shares that email.
--   * Exact row-count guard (@Expected) - any mismatch rolls back with nothing changed.
--   * Prints a rollback UPDATE per row BEFORE changing anything.
--   * @Commit = 0 is a dry run.
--
-- CONFIRM BEFORE RUNNING. delete_flag = 'Y' on the login means deactivated, which is
-- usually but not always "left the company". Confirm the list with HR / the roster, and
-- decide whether any territory needs a manager address instead of NULL.
--
-- NOT INCLUDED (need a separate decision): reps with no matching login at all
-- (Breunig 8827, Schrupp 18158, Toth 1037, Kirsch 1015, IMC Rep 1014, Claussen 1061 and
-- the idle @alltileccs.com ones) - the old-domain population, see
-- Fix-Salesrep-Email-Domain-Swap.sql.
--
-- Not a counter issue (UPDATE only). contacts triggers may restamp last_maintained_by /
-- date_last_modified - expected.
-- No USE statement. Play = P21Dev.allsurfaces.com / P21Play.  Prod = P21.allsurfaces.com / P21.

SET NOCOUNT ON;

DECLARE @Commit   bit = 0;    -- 0 = dry run (rolls back), 1 = commit
DECLARE @Expected int = 21;

CREATE TABLE #target (id int NOT NULL PRIMARY KEY, expected_email varchar(255) NOT NULL);
INSERT INTO #target (id, expected_email) VALUES
 (1083 ,'jsharer@allsurfaces.com'),     -- Josh Sharer
 (1084 ,'adesten@allsurfaces.com'),     -- Anna Desten
 (1085 ,'jschobinger@allsurfaces.com'), -- Jacob Schobinger
 (38104,'ashurman@allsurfaces.com'),    -- Alec Shurman
 (1027 ,'wbogner@allsurfaces.com'),     -- Will Bogner
 (1059 ,'jkinzel@allsurfaces.com'),     -- Julie Kinzel
 (1088 ,'rchambers@allsurfaces.com'),   -- Ray Chambers
 (1071 ,'jwalther@allsurfaces.com'),    -- James Walther
 (1329 ,'klowman@allsurfaces.com'),     -- Kirk Lowman
 (1205 ,'sgloe@allsurfaces.com'),       -- Steve Gloe
 (1338 ,'tmcdowell@allsurfaces.com'),   -- Trent McDowell
 (1092 ,'jprentice@allsurfaces.com'),   -- John Prentice
 (1019 ,'rvanbrunt@allsurfaces.com'),   -- Ryan Van Brunt
 (1011 ,'gheyman@alltileccs.com'),      -- Glenn Heyman (idle)
 (1013 ,'dgreen@alltileccs.com'),       -- Declan Green (idle)
 (1032 ,'jkozeny@alltileccs.com'),      -- Jonathan Kozeny (idle)
 (1035 ,'rkneuvean@alltileccs.com'),    -- Richard Kneuvean (idle)
 (1039 ,'nmrugacz@alltileccs.com'),     -- Doris Rove-Stevens (idle; email is NMRUGACZ's)
 (1055 ,'pstollberg@alltileccs.com'),   -- Peter Stollberg (idle)
 (1271 ,'slanning@allsurfaces.com'),    -- Sam Lanning (idle)
 (25988,'jtsapralis@alltileccs.com');   -- Jessica Tsapralis (idle)

-- Rows that pass the run-time validation
SELECT c.id, c.first_name, c.last_name, c.email_address
INTO   #valid
FROM   dbo.contacts c
JOIN   #target t ON t.id = c.id AND t.expected_email = c.email_address
WHERE  c.salesrep = 'Y' AND c.delete_flag = 'N'
  AND  EXISTS     (SELECT 1 FROM dbo.users u WHERE u.email_address = c.email_address AND u.delete_flag = 'Y')
  AND  NOT EXISTS (SELECT 1 FROM dbo.users u WHERE u.email_address = c.email_address AND u.delete_flag = 'N');

SELECT 'TARGET NOT VALID (will be ignored / blocks commit)' AS step, t.id, t.expected_email, c.email_address AS current_email
FROM #target t LEFT JOIN dbo.contacts c ON c.id = t.id
WHERE t.id NOT IN (SELECT id FROM #valid);

SELECT 'BEFORE' AS step, * FROM #valid ORDER BY id;

-- Rollback statements - save this output before committing
SELECT 'UPDATE dbo.contacts SET email_address = ''' + email_address + ''' WHERE id = ' + CAST(id AS varchar(10)) + ';' AS rollback_stmt
FROM #valid ORDER BY id;

BEGIN TRAN;

UPDATE c SET c.email_address = NULL
FROM dbo.contacts c JOIN #valid v ON v.id = c.id;

IF @@ROWCOUNT <> @Expected
BEGIN
    PRINT 'Row count <> ' + CAST(@Expected AS varchar(10)) + '. Rolling back, nothing changed.';
    ROLLBACK TRAN;
END
ELSE
BEGIN
    SELECT 'AFTER' AS step, c.id, c.first_name, c.last_name, c.email_address, c.last_maintained_by, c.date_last_modified
    FROM dbo.contacts c JOIN #valid v ON v.id = c.id ORDER BY c.id;

    IF @Commit = 1 BEGIN COMMIT TRAN; PRINT 'Committed.'; END
    ELSE            BEGIN ROLLBACK TRAN; PRINT 'Dry run - rolled back. Set @Commit = 1 to apply.'; END
END

-- VERIFY: should be 0 rows still holding the old emails after a commit
SELECT 'VERIFY still-set' AS step, c.id, c.email_address
FROM dbo.contacts c JOIN #target t ON t.id = c.id
WHERE c.email_address IS NOT NULL;

DROP TABLE #valid; DROP TABLE #target;
