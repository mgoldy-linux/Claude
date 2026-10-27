-- Fix-Salesrep-Email-Domain-Swap.sql
-- 2026-10-26, MG. Narrower sibling of Fix-Blank-Salesrep-Emails-From-Login.sql
-- (2026-09-23, which handles the NULL population and was never run on Prod).
--
-- PROBLEM. p21_view_alert_oe_OrderEntry line 118 derives the OE alert's
-- <primary_salesrep_email> token from contacts.email_address:
--     line 366: INNER JOIN oe_hdr_salesrep ... AND primary_salesrep = 'Y'
--     line 373: LEFT  JOIN contacts AS contacts_salesrep ON (oe_hdr_salesrep.salesrep_id = contacts_salesrep.id)
--     line 118: dbo.p21_fn_validate_email_address(contacts_salesrep.email_address) 'primary_salesrep_email'
-- A population of real salesreps still carries @alltileccs.com there, left behind
-- by the alltileccs.com -> allsurfaces.com migration that updated logins only.
-- Those addresses are NOT blank -- they look deliverable and go nowhere, which is
-- a candidate cause of the alert send failures (reason_cd 1060 'Email system down').
-- Prod, 2026-10-26: 17 such reps are primary rep on live orders in the last 60 days.
--
-- SCOPE -- deliberately only a DOMAIN SWAP, nothing else:
--   * contacts.salesrep = 'Y'                         (authoritative salesrep flag)
--   * contact email ends @alltileccs.com, single address (no ';')
--   * matched login has delete_flag = 'N' and no '** LEFT%' marker
--   * login email ends @allsurfaces.com
--   * the LOCAL PARTS ARE IDENTICAL
--
-- That last predicate is what makes this safe. The contact->login join is a fuzzy
-- name match (contact_id is sparse, nicknames beat first_name -- see
-- feedback_p21_salesrep_contact_login_email_gap). Requiring identical local parts
-- means even a wrong login match cannot change the address to someone else's: the
-- only thing that can ever change is the text after the '@'.
--
-- DELIBERATELY NOT IN SCOPE (each needs a human decision, do not widen this script):
--   * contacts.email_address IS NULL             -- the 9/23 script's population
--   * house / bucket accounts (All Surfaces House *, Walcro House ###, Shag Tools
--     House ###, Vendor Rep, '( Unassigned )') -- salesrep='Y' but no mailbox BY
--     DESIGN; these are the real source of 'Sales Rep <>' and are correct as-is
--   * local parts that DIFFER (Kevin Isken kisken@ vs login kevini@;
--     Doris Rove-Stevens contact holds nmrugacz@, someone else's local part)
--   * logins whose own email is still @alltileccs.com (nothing to copy)
--   * multi-address contacts (Steven Johnson holds two, ';' separated)
--
-- No USE statement -- run against a connection you have already confirmed.
-- Play = P21Dev.allsurfaces.com / P21Play.  Prod = P21.allsurfaces.com / P21.

SET NOCOUNT ON;

------------------------------------------------------------------------------
-- 0) Guard: confirm where you are before anything else.
------------------------------------------------------------------------------
SELECT srv = @@SERVERNAME, db = DB_NAME(), who = SUSER_SNAME(), run_at = GETDATE();

------------------------------------------------------------------------------
-- 1) Build the candidate set once, into a temp table.
------------------------------------------------------------------------------
IF OBJECT_ID('tempdb..#swap') IS NOT NULL DROP TABLE #swap;

;WITH cand AS (
    SELECT  c.id            AS contact_id,
            c.first_name,
            c.last_name,
            c.email_address AS contact_email,
            cud.nickname
    FROM        dbo.contacts    c
    LEFT JOIN   dbo.contacts_ud cud ON cud.id = c.id
    WHERE   c.salesrep      = 'Y'
      AND   c.email_address LIKE '%@alltileccs.com'
      AND   c.email_address NOT LIKE '%;%'          -- single address only
)
SELECT  b.contact_id,
        rep            = b.first_name + ' ' + b.last_name,
        old_email      = b.contact_email,
        new_email      = u.email_address,
        login_id       = u.id,
        login_deleted  = u.delete_flag
INTO    #swap
FROM        cand b
OUTER APPLY (
    SELECT TOP 1 u2.*
    FROM   dbo.users u2
    WHERE  u2.contact_id = b.contact_id
       OR (b.nickname IS NOT NULL AND b.nickname NOT LIKE '%inactive%'
           AND u2.name LIKE '%' + b.nickname   + '%' + b.last_name + '%')
       OR  u2.name LIKE '%' + b.first_name + '%' + b.last_name + '%'
    ORDER BY CASE WHEN u2.contact_id = b.contact_id THEN 0
                  WHEN b.nickname IS NOT NULL AND b.nickname NOT LIKE '%inactive%'
                       AND u2.name LIKE '%' + b.nickname + '%' + b.last_name + '%' THEN 1
                  ELSE 2 END
) u
WHERE   u.email_address IS NOT NULL
  AND   u.email_address LIKE '%@allsurfaces.com'
  AND   u.delete_flag    = 'N'
  AND   u.name      NOT LIKE '%** LEFT%'
  -- the safety predicate: pure domain swap, identical local part
  AND   LEFT(b.contact_email, CHARINDEX('@', b.contact_email))
      = LEFT(u.email_address, CHARINDEX('@', u.email_address));

------------------------------------------------------------------------------
-- 2) Preview -- read this before running section 4.
------------------------------------------------------------------------------
SELECT * FROM #swap ORDER BY rep;
SELECT rows_to_update = COUNT(*) FROM #swap;

------------------------------------------------------------------------------
-- 3) Rollback script -- SAVE THIS OUTPUT before updating.
------------------------------------------------------------------------------
SELECT rollback_stmt =
       'UPDATE dbo.contacts SET email_address = ' + QUOTENAME(old_email, '''')
       + ' WHERE id = ' + QUOTENAME(contact_id, '''') + ';   -- ' + rep
FROM   #swap
ORDER  BY rep;

------------------------------------------------------------------------------
-- 4) The update. Uncomment to run. Explicit transaction; verify, then COMMIT.
------------------------------------------------------------------------------
--BEGIN TRANSACTION;

--    UPDATE  c
--    SET     c.email_address      = s.new_email,
--            c.date_last_modified = GETDATE(),
--            c.last_maintained_by = SUSER_SNAME()
--    FROM    dbo.contacts c
--    JOIN    #swap        s ON s.contact_id = c.id
--    WHERE   c.email_address = s.old_email;      -- re-assert, guards a concurrent change

--    SELECT rows_changed = @@ROWCOUNT;

--    -- still-wrong count must be 0 for the rows we touched
--    SELECT leftover = COUNT(*)
--    FROM   dbo.contacts c JOIN #swap s ON s.contact_id = c.id
--    WHERE  c.email_address LIKE '%@alltileccs.com';

--COMMIT TRANSACTION;      -- or ROLLBACK TRANSACTION if the counts look wrong

------------------------------------------------------------------------------
-- 5) Verify through the alert view itself -- the only check that proves the
--    token resolves. Run before AND after; expect @alltileccs.com -> @allsurfaces.com
--    and NO row moving to/from the <email_not_found/> marker.
------------------------------------------------------------------------------
--SELECT  v.primary_salesrep_id,
--        v.primary_salesrep_name,
--        v.primary_salesrep_email,
--        orders = COUNT(DISTINCT v.order_no)
--FROM    dbo.p21_view_alert_oe_OrderEntry v
--WHERE   v.primary_salesrep_id IN (SELECT contact_id FROM #swap)
--GROUP BY v.primary_salesrep_id, v.primary_salesrep_name, v.primary_salesrep_email
--ORDER BY v.primary_salesrep_name;
