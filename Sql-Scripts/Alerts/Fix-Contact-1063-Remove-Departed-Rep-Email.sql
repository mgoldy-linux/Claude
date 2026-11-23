-- Fix-Contact-1063-Remove-Departed-Rep-Email.sql
-- 2026-11-23, MG. SA 59679 (Low Margin alert email went to departed rep Kevin Wilde).
--
-- CAUSE. contacts.id 1063 was renamed to the placeholder "Open Michigan/Blakely"
-- (last modified 5/1/2024 by kbenish) but kept email_address = kwilde@allsurfaces.com.
-- User KWILDE is flagged '** LEFT 03/2024 **', delete_flag = 'Y'. Every alert that
-- uses <primary_salesrep_email> (p21_view_alert_oe_OrderEntry line 118, from
-- contacts via oe_hdr_salesrep.primary_salesrep = 'Y') sends to him whenever 1063
-- is the primary rep: ~23,000 orders since 1/2024, ~1,100 in the last 90 days (DW 11/23).
--
-- FIX. NULL the email on contact 1063. The other "Open ..." placeholders (1020, 1031,
-- 1038, 1093) already hold NULL, so this makes 1063 behave like them:
-- p21_fn_validate_email_address(NULL) returns '<email_not_found/>', the flag the
-- alert SPs already handle for rep contacts with no mailbox.
--
-- NOT a counter issue (UPDATE, no INSERT). Triggers on contacts: t_contacts_iu and
-- t_contact_MM_direct_fax_u are enabled and may restamp last_maintained_by /
-- date_last_modified -- expected, not part of the fix.
--
-- No USE statement -- run against a connection you have already confirmed.
-- Play = P21Dev.allsurfaces.com / P21Play.  Prod = P21.allsurfaces.com / P21.
-- Run Play first. Roll back (leave @Commit = 0) unless the BEFORE row matches.

SET NOCOUNT ON;

DECLARE @Commit bit = 0;   -- 0 = dry run (rolls back), 1 = commit

-- BEFORE
SELECT 'BEFORE' AS step, id, first_name, last_name, email_address, delete_flag,
       last_maintained_by, date_last_modified
FROM dbo.contacts WHERE id = 1063;

BEGIN TRAN;

UPDATE dbo.contacts
SET    email_address = NULL
WHERE  id = 1063
  AND  first_name = 'Open'
  AND  last_name  = 'Michigan/Blakely'
  AND  email_address = 'kwilde@allsurfaces.com';   -- guard: only if it is still the stale value

IF @@ROWCOUNT <> 1
BEGIN
    PRINT 'Expected exactly 1 row (id 1063 / Open Michigan/Blakely / kwilde@). Rolling back.';
    ROLLBACK TRAN;
END
ELSE
BEGIN
    -- AFTER (inside the transaction)
    SELECT 'AFTER' AS step, id, first_name, last_name, email_address, delete_flag,
           last_maintained_by, date_last_modified
    FROM dbo.contacts WHERE id = 1063;

    IF @Commit = 1
    BEGIN COMMIT TRAN; PRINT 'Committed.'; END
    ELSE
    BEGIN ROLLBACK TRAN; PRINT 'Dry run - rolled back. Set @Commit = 1 to apply.'; END
END

-- VERIFY (after a commit): should show email_address NULL and the token flag
SELECT 'VERIFY' AS step, id, email_address,
       dbo.p21_fn_validate_email_address(email_address) AS alert_token_value
FROM dbo.contacts WHERE id = 1063;

-- ROLLBACK (manual, if ever needed):
-- UPDATE dbo.contacts SET email_address = 'kwilde@allsurfaces.com' WHERE id = 1063;
