/*==============================================================================
  Set-Play-Alert-Recipients-MgoldynOnly.sql     PLAY ONLY (USE P21Play; check the server/db line it prints first).

  Purpose: after a Play refresh the Low Margin family comes back from Prod with Prod's
  REAL recipients (Alex, Erik, Justine, the order taker, the sales rep, the RSM ...) and
  Play has live SMTP. Before activating any of these alerts to test, only
  mgoldyn@allsurfaces.com may stay active. This deactivates (row_status_flag 705) every
  other recipient row on the family. Rows are NOT deleted, so it is reversible.

  SCOPE: alerts named 'Low%Margin Alert%' except the legacy single-alerts 97 and 100.
         (Covers 104, 105, 106, 107, Prod's Pricing Review alert, and Play's own 110 if it exists.)

  Token recipients (<taker_email>, <primary_salesrep_email>, <rsm_email>, ...) are real
  people at send time, so they are deactivated like any other address.

  It does NOT add a recipient. Prod's Pricing Review alert has no mgoldyn row, so after
  this runs it shows up under "NO ACTIVE RECIPIENT" - add mgoldyn in the Alert Maintenance
  client (preferred over raw INSERT; see the alert_recipient counter history).

  Run as written. Output: BEFORE list, then AFTER, the alerts left with no recipient,
  and the restore statements (save them if you want to put Prod's list back).
==============================================================================*/
USE P21Play;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

SELECT srv = @@SERVERNAME, db = DB_NAME(), who = SUSER_SNAME();   -- confirm Dev server / P21Play before reading on
GO

IF OBJECT_ID('tempdb..#fam') IS NOT NULL DROP TABLE #fam;
SELECT  ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag AS alert_status,
        r.alert_recipient_uid, r.alert_email_name, r.alert_email_address,
        r.recipient_type_cd, r.row_status_flag AS recipient_status
INTO    #fam
FROM    dbo.alert_implementation ai
JOIN    dbo.alert_message   am ON am.alert_implementation_uid = ai.alert_implementation_uid
JOIN    dbo.alert_recipient r  ON r.alert_message_uid = am.alert_message_uid
WHERE   ai.alert_implementation_name LIKE 'Low%Margin Alert%'
  AND   ai.alert_implementation_uid NOT IN (97, 100);

PRINT '=============== BEFORE: active recipients that are NOT mgoldyn ===============';
SELECT alert_implementation_uid, alert_implementation_name, alert_email_name, alert_email_address,
       recipient_type_cd, risk = CASE WHEN alert_email_address LIKE '<%' THEN 'TOKEN - real person at send time' ELSE 'REAL ADDRESS' END
FROM   #fam
WHERE  recipient_status = 704
  AND  alert_email_address <> 'mgoldyn@allsurfaces.com'
ORDER  BY alert_implementation_uid, recipient_type_cd, alert_email_address;

BEGIN TRY
    BEGIN TRAN;

    UPDATE r
    SET    r.row_status_flag = 705,
           r.date_last_modified = GETDATE(),
           r.last_maintained_by = 'MGOLDYN'
    FROM   dbo.alert_recipient r
    JOIN   #fam f ON f.alert_recipient_uid = r.alert_recipient_uid
    WHERE  f.recipient_status = 704
      AND  f.alert_email_address <> 'mgoldyn@allsurfaces.com';
    DECLARE @n int = @@ROWCOUNT;

    COMMIT;
    PRINT 'COMMITTED - ' + CAST(@n AS varchar(10)) + ' recipient row(s) set to 705.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    PRINT 'ROLLED BACK ON ERROR - ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=============== AFTER: every ACTIVE recipient on the family (expect mgoldyn only) ===============';
SELECT ai.alert_implementation_uid, ai.alert_implementation_name,
       status_ = CASE ai.row_status_flag WHEN 704 THEN 'ACTIVE' WHEN 705 THEN 'INACTIVE' END,
       r.alert_email_address, r.recipient_type_cd
FROM   dbo.alert_implementation ai
JOIN   dbo.alert_message   am ON am.alert_implementation_uid = ai.alert_implementation_uid
JOIN   dbo.alert_recipient r  ON r.alert_message_uid = am.alert_message_uid AND r.row_status_flag = 704
WHERE  ai.alert_implementation_name LIKE 'Low%Margin Alert%'
  AND  ai.alert_implementation_uid NOT IN (97, 100)
ORDER  BY ai.alert_implementation_uid, r.alert_email_address;

PRINT '=============== NO ACTIVE RECIPIENT (add mgoldyn in the client before testing these) ===============';
SELECT ai.alert_implementation_uid, ai.alert_implementation_name,
       status_ = CASE ai.row_status_flag WHEN 704 THEN 'ACTIVE' WHEN 705 THEN 'INACTIVE' END
FROM   dbo.alert_implementation ai
WHERE  ai.alert_implementation_name LIKE 'Low%Margin Alert%'
  AND  ai.alert_implementation_uid NOT IN (97, 100)
  AND  NOT EXISTS (SELECT 1 FROM dbo.alert_message am
                   JOIN dbo.alert_recipient r ON r.alert_message_uid = am.alert_message_uid AND r.row_status_flag = 704
                   WHERE am.alert_implementation_uid = ai.alert_implementation_uid);

PRINT '=============== RESTORE statements (puts Prod''s list back) ===============';
SELECT restore_stmt = 'UPDATE dbo.alert_recipient SET row_status_flag = 704 WHERE alert_recipient_uid = '
                    + CAST(alert_recipient_uid AS varchar(12)) + ';   -- uid ' + CAST(alert_implementation_uid AS varchar(6))
                    + ' ' + alert_email_address
FROM   #fam
WHERE  recipient_status = 704
  AND  alert_email_address <> 'mgoldyn@allsurfaces.com'
ORDER  BY alert_implementation_uid, alert_recipient_uid;
GO
