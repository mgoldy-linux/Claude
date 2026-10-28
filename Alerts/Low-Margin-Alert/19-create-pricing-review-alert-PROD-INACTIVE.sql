/*==============================================================================
  19 — New "Pricing Review" alert, created INACTIVE — PROD
  Target : P21 (Production).  Play twin: 19-create-pricing-review-alert-PLAY.sql
  Author : Mark Goldyn / Claude          Date: 2026-10-28

  *** THIS FILE RUNS AS-IS. DO NOT UNCOMMENT ANYTHING. ***
  DEPENDS ON: 16-18 (view columns) and 17 (tokens 747-749) already run on Prod.

  DIFFERENCES FROM THE PLAY SCRIPT — on purpose:
    * It does NOT touch alert 104. Play's script appended route_pricing_only = 'N'
      to 104 in the same transaction, which on Prod would pull ~26% of 104's
      orders away from the Team while the new alert is still inactive — they would
      reach nobody. That exclusion moves to 21-go-live, which does the three things
      together: exclusion on 104 + its grid row + activate the new alert.
    * Recipients are Evan's: Alex Sivongsay and Erik Bullock (To). Erik's address is
      read from dbo.users (id EBULLOCK) and the script aborts unless that resolves
      to one active, valid address. Nothing is sent while the alert is 705.
    * Subject is derived from alert 104's (Prod has no environment prefix on it) and
      the footer ends the way Prod's 104 footer does, with no "(Sent from ...)" line —
      not Play's "[P21Play]" / "(Sent from P21Play)" text.

  WHAT IT CREATES (INACTIVE, row_status_flag 705)
    alert_implementation  "Low Margin Alert - Pricing Review (Std > Supplier)"
    alert_message         cloned from 104's, + a "Supplier Cost:" line, + its own footer
    alert_recipient       Alex Sivongsay, Erik Bullock (To)
  Expected uids from the 2026-10-28 export: alert 108, message 111 (sequences
  107 / 110 + 1). Play's were 110 / 113 — uids differ between environments, so
  later scripts look the alert up by NAME, never by uid.

  GUARDS (any failure rolls the whole thing back): alert not already present;
  counters at-or-above their table maxes; new where_clause = 104's current
  where_clause + the route predicate (so the two cannot have drifted);
  104's message contains the text we replace; 104's footer still has the expected notes.

  ROLLBACK at the bottom, commented on purpose.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @name varchar(255) = 'Low Margin Alert - Pricing Review (Std > Supplier)';
DECLARE @crlf varchar(2)   = CHAR(13) + CHAR(10);

PRINT '=============== BEFORE (counter check - read only) ===============';
SELECT seq_impl = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation'),
       max_impl = (SELECT MAX(alert_implementation_uid) FROM dbo.alert_implementation),
       seq_msg  = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_message'),
       max_msg  = (SELECT MAX(alert_message_uid) FROM dbo.alert_message),
       seq_rcpt = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_recipient'),
       max_rcpt = (SELECT MAX(alert_recipient_uid) FROM dbo.alert_recipient);

BEGIN TRY
  BEGIN TRAN;

  IF EXISTS (SELECT 1 FROM dbo.alert_implementation WHERE alert_implementation_name = @name)
    BEGIN RAISERROR('Alert already exists - nothing done.',16,1); END

  IF (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation') < (SELECT MAX(alert_implementation_uid) FROM dbo.alert_implementation)
  OR (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_message')        < (SELECT MAX(alert_message_uid) FROM dbo.alert_message)
  OR (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_recipient')      < (SELECT MAX(alert_recipient_uid) FROM dbo.alert_recipient)
    BEGIN RAISERROR('A sequence is behind its table - fix the counter first.',16,1); END

  -- the new clause = 104's clause + the route predicate; refuse to proceed if 104 has drifted
  DECLARE @wc varchar(max) =
    'total_amount > 1000 AND customer_id NOT IN (3021352,3023035,3023036) AND corp_address_id <> 1046538 AND taker NOT LIKE ''%ESTORE%''  AND product_group_id NOT IN (''OCHARGE'',''SAMPLES'',''PAD'',''SURFACE'') AND new_order = ''Y'' AND extended_standard_cost > ''500'' AND low_margin_flag = ''Y'' AND route_pricing_only = ''Y'' AND job_name NOT LIKE ''%CLOSEOUT%'' AND job_name NOT LIKE ''%E&O%'' AND rma_flag <> ''Y''';
  IF REPLACE(@wc, ' AND route_pricing_only = ''Y''', '') <>
     (SELECT CAST(where_clause AS varchar(max)) FROM dbo.alert_implementation WHERE alert_implementation_uid = 104)
    BEGIN RAISERROR('Alert 104 where_clause differs from the expected text - stop and re-diff.',16,1); END

  DECLARE @m104 int = (SELECT alert_message_uid FROM dbo.alert_message WHERE alert_implementation_uid = 104 AND row_status_flag = 704);
  DECLARE @subj varchar(500) = REPLACE((SELECT subject FROM dbo.alert_message WHERE alert_message_uid = @m104),
                                       'Low Margin - Order#', 'Low Margin - Pricing Review - Order#');
  IF @subj = (SELECT subject FROM dbo.alert_message WHERE alert_message_uid = @m104)
    BEGIN RAISERROR('104 subject does not contain "Low Margin - Order#" - cannot derive the new subject.',16,1); END

  DECLARE @li varchar(max) = REPLACE(CAST((SELECT line_item FROM dbo.alert_message WHERE alert_message_uid = @m104) AS varchar(max)),
                 'Standard Cost: $<unit_standard_cost>',
                 'Standard Cost: $<unit_standard_cost>' + @crlf + 'Supplier Cost: $<unit_supplier_cost>');
  IF @li = CAST((SELECT line_item FROM dbo.alert_message WHERE alert_message_uid = @m104) AS varchar(max))
    BEGIN RAISERROR('104 line_item has no "Standard Cost: $<unit_standard_cost>" - cannot add the Supplier Cost line.',16,1); END

  -- Prod's 104 footer ends at "Email generated by P21, Have a great day!" (no environment label,
  -- unlike Play's "(Sent from P21Play)"), and carries the same Extended-cost and contact notes
  -- used below. Refuse to proceed if that has changed, so the new footer cannot drift from 104's.
  DECLARE @f104 varchar(max) = CAST((SELECT footer FROM dbo.alert_message WHERE alert_message_uid = @m104) AS varchar(max));
  IF @f104 NOT LIKE '%Email generated by P21, Have a great day!%'
  OR @f104 NOT LIKE '%Note: Extended Standard Cost is calculated using the item''s default stocking unit%'
  OR @f104 NOT LIKE '%For MAC or Supplier Cost questions, please contact Purchasing Team.%'
    BEGIN RAISERROR('104 footer no longer has the expected notes - re-read it before building the new one.',16,1); END

  DECLARE @erik varchar(255) = (SELECT TOP 1 email_address FROM dbo.users WHERE id = 'EBULLOCK' AND delete_flag = 'N');
  IF @erik IS NULL OR @erik NOT LIKE '%_@_%._%' OR @erik LIKE '%;%' OR @erik LIKE '%@alltileccs.com'
    BEGIN RAISERROR('Could not resolve a single valid address for EBULLOCK.',16,1); END

  DECLARE @type_uid int = (SELECT alert_type_uid FROM dbo.alert_implementation WHERE alert_implementation_uid = 104);
  DECLARE @ai int = NEXT VALUE FOR dbo.seq_alert_implementation;
  DECLARE @am int = NEXT VALUE FOR dbo.seq_alert_message;

  /* ---- 1. the alert, INACTIVE (705); scheduler fields copied from 104 ---- */
  INSERT INTO dbo.alert_implementation
        (alert_implementation_uid, alert_type_uid, alert_implementation_name,
         activation_date, expiration_date, date_created, date_last_modified,
         last_maintained_by, row_status_flag, where_clause, execution_mode_cd,
         job_id, last_execution_error, email_notification_flag, task_notification_flag,
         next_execution_start_point)
  SELECT @ai, @type_uid, @name,
         CAST(CAST(GETDATE() AS date) AS datetime), '2049-12-31 23:59:59', GETDATE(), GETDATE(),
         'MGOLDYN', 705, @wc, a.execution_mode_cd,
         ISNULL(a.job_id, ''), 0, a.email_notification_flag, a.task_notification_flag,
         a.next_execution_start_point
  FROM   dbo.alert_implementation a WHERE a.alert_implementation_uid = 104;
  DECLARE @n1 int = @@ROWCOUNT;

  /* ---- 2. its message ---- */
  INSERT INTO dbo.alert_message
        (alert_message_uid, alert_implementation_uid, row_status_flag,
         date_created, date_last_modified, last_maintained_by,
         sender_name, subject, header, line_item, footer)
  SELECT @am, @ai, 704, GETDATE(), GETDATE(), 'MGOLDYN',
         am.sender_name, @subj, CAST(am.header AS varchar(max)), @li,
         'Note: This order is acceptable against MAC but not against Standard Cost, and Standard Cost is above Supplier Cost - consistent with a deliberate Standard Cost increase. It has been routed to Pricing only; the Sales team has NOT been copied on this one.'
         + @crlf + @crlf +
         'Note: Extended Standard Cost is calculated using the item''s default stocking unit, not the order unit of measure. When these differ (e.g., ordered in cartons but costed per square foot), the extended cost may appear disproportionate to the unit price shown.'
         + @crlf + @crlf +
         'Note: For MAC or Supplier Cost questions, please contact Purchasing Team. For Standard Cost or Sell Price questions, please contact pricingsupport@allsurfaces.com. For Sales Rep assignment questions, please contact customermaintenance@allsurfaces.com.'
         + @crlf + @crlf +
         'Email generated by P21, Have a great day!'
  FROM dbo.alert_message am WHERE am.alert_message_uid = @m104;
  DECLARE @n2 int = @@ROWCOUNT;

  /* ---- 3. recipients: To = 1281; record_type 1059 = Email Recipient ---- */
  INSERT INTO dbo.alert_recipient
        (alert_recipient_uid, alert_message_uid, alert_email_name, alert_email_address,
         row_status_flag, date_created, date_last_modified, last_maintained_by,
         record_type_cd, recipient_type_cd)
  SELECT NEXT VALUE FOR dbo.seq_alert_recipient OVER (ORDER BY v.ord), @am, v.nm, v.addr,
         704, GETDATE(), GETDATE(), 'MGOLDYN', 1059, 1281
  FROM (VALUES (1, 'Alex Sivongsay', 'asivongsay@allsurfaces.com'),
               (2, 'Erik Bullock',   @erik)) AS v(ord, nm, addr);
  DECLARE @n3 int = @@ROWCOUNT;

  IF @n1 = 1 AND @n2 = 1 AND @n3 = 2
    BEGIN COMMIT;
          PRINT 'COMMITTED. New alert uid=' + CAST(@ai AS varchar(10))
              + ', message uid=' + CAST(@am AS varchar(10)) + ', created INACTIVE (705). Alert 104 untouched.'; END
  ELSE
    BEGIN ROLLBACK;
          PRINT 'ROLLED BACK - rows ' + CAST(@n1 AS varchar(5)) + '/' + CAST(@n2 AS varchar(5)) + '/' + CAST(@n3 AS varchar(5)) + ', expected 1/1/2.'; END
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK;
  PRINT 'ROLLED BACK ON ERROR - ' + ERROR_MESSAGE();
END CATCH;
GO

/*------------------------------ VERIFY ------------------------------------*/
SELECT ai.alert_implementation_uid, ai.alert_implementation_name,
       status_ = CASE ai.row_status_flag WHEN 704 THEN 'ACTIVE' WHEN 705 THEN 'INACTIVE' END,
       am.alert_message_uid, am.subject, wc = CAST(ai.where_clause AS varchar(max))
FROM   dbo.alert_implementation ai
LEFT JOIN dbo.alert_message am ON am.alert_implementation_uid = ai.alert_implementation_uid
WHERE  ai.alert_implementation_uid = 104
   OR  ai.alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)';

SELECT r.alert_recipient_uid, r.alert_email_name, r.alert_email_address, r.recipient_type_cd, r.row_status_flag
FROM   dbo.alert_recipient r
JOIN   dbo.alert_message am ON am.alert_message_uid = r.alert_message_uid
JOIN   dbo.alert_implementation ai ON ai.alert_implementation_uid = am.alert_implementation_uid
WHERE  ai.alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)';

SELECT seq_impl = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation'),
       max_impl = (SELECT MAX(alert_implementation_uid) FROM dbo.alert_implementation),
       seq_msg  = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_message'),
       max_msg  = (SELECT MAX(alert_message_uid) FROM dbo.alert_message),
       seq_rcpt = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_recipient'),
       max_rcpt = (SELECT MAX(alert_recipient_uid) FROM dbo.alert_recipient);
GO

/*=============================== ROLLBACK ===================================
  COMMENTED ON PURPOSE. Removes the new alert (works whether or not it is active;
  if 21-go-live has run, revert that first).
=============================================================================
USE P21;
GO
DECLARE @ai int = (SELECT alert_implementation_uid FROM dbo.alert_implementation
                   WHERE alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)');
DELETE q FROM dbo.Alert_implementation_query q WHERE q.alert_implementation_uid = @ai;
DELETE r FROM dbo.alert_recipient r
JOIN dbo.alert_message am ON am.alert_message_uid = r.alert_message_uid
WHERE am.alert_implementation_uid = @ai;
DELETE FROM dbo.alert_message        WHERE alert_implementation_uid = @ai;
DELETE FROM dbo.alert_implementation WHERE alert_implementation_uid = @ai;
PRINT 'new alert removed.';
GO
=============================================================================*/
