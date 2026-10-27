-- ORIGINAL dbo.p21_sp_send_mail from P21Play, captured 2026-10-26T11:09:11 -- RESTORE SCRIPT
-- Run this verbatim to undo the Play test stub.



------------------------------------------------------------------------------
--Function:	p21_sp_send_mail
--Returns:	Integer
--		SUCCESS = 1
--		NoWork  = 0
--		FAIL = -11 for MAPI or -12 for SMTP

--Description:	To send out email useing either MAPI or SMTP.
--------------------------------------------------------------------------------
--Copyright © 2002 Prophet 21, Inc.  All Rights Reserved.
--Any distribution of the source code by other than Prophet 21 is prohibited.
------------------------------------------------------------------------------

--RGB 11/4/03 - Scopus 46916: Change mail SPs to allow for more recipients and other.
--modify all variables that were varchar(255) to varchar(8000)

ALTER PROCEDURE p21_sp_send_mail
(
   @avc255_Recipients varchar(8000),
   @avc255_Subject varchar(8000),
   @avc8000_EMailMessage NVARCHAR(MAX),
   @ac1_CallFromWithinMailBO CHAR(1) = 'N', --Optional
   @avc255_Senders varchar(8000) = '', --Optional
   @avc255_Attachedfiles varchar(8000) = '', --Optional
   @ac1_UseSystemAlert char(1) = 'Y', --Optional
   @avc255_ccRecipients varchar(8000) = '', --Optional
   @avc255_bccRecipients varchar(8000) = '' --Optional
)

AS
BEGIN
   SET NOCOUNT ON
   DECLARE @li_RC int,
           @MailType varchar(20)

   SET @li_RC = 0

   --***** Get Email typy *****--
   SELECT @MailType = VALUE FROM SYSTEM_SETTING WHERE NAME = 'email_type'
   IF @MailType = '' OR @MailType IS NULL
      SET @MailType = 'MAPI'
   IF @avc255_Senders = ''
      SET @MailType = 'MAPI'

   IF @MailType = 'SMTP'
   BEGIN
      EXEC @li_RC = p21_sp_send_smtpmail @avc255_Recipients, 
                                         @avc255_Subject, 
                                         @avc8000_EMailMessage, 
                                         @avc255_Senders, 
                                         @avc255_AttachedFiles,
                                         @ac1_UseSystemAlert,
                                         @ac1_CallFromWithinMailBO,
                                         @avc255_ccRecipients,
                                         @avc255_bccRecipients
      IF @li_RC = -1
         SET @li_RC = -12
   END
   ELSE
      IF @MailType = 'MAPI'
      BEGIN
         EXEC @li_RC = p21_sp_send_mapimail @avc255_Recipients, 
                                            @avc255_Subject, 
                                            @avc8000_EMailMessage, 
                                            @avc255_Attachedfiles,
                                            @ac1_UseSystemAlert,
                                            @ac1_CallFromWithinMailBO,
                                            @avc255_ccRecipients,
                                            @avc255_bccRecipients,
											@avc255_Senders
         IF @li_RC = -1
            SET @li_RC = -11
      END
   RETURN @li_RC
END

------------------------------------------------------------------------------
--Revision History
--Ver Init  Date     Case & Description

--Lib RZ 11/13/02 - DT 1003816 - Email - F12019 - CC Checkbox needs to be added to the email pop-up window.
--Key RZ 05/08/02 - Feature 12019 - Ability to email forms.
--                                  Initial Version.
------------------------------------------------------------------------------

-- $Author: Ricardo.aguirre $
-- $Revision: 12 $
-- $Date: 9/30/15 4:31p $
-- $Log: /Server/CommerceCenter/Z_Elf (12.15)/OneOffs/12.15.1854.C/Stored Procedures/p21_sp_send_mail.sql $
-- 
-- 12    9/30/15 4:31p Ricardo.aguirre
-- DEV: NH
-- DBA: RAR
-- Scopus# 1328799: Modified the message parameter to accept
-- nvarchar(MAX).
-- b012_015_043355a-f.sql
-- 
-- 10    11/20/14 5:03p Jesus.blanco
-- DEV: B. Hogan-Perry
-- DBA: j.blanco
-- Scopus 1265962: Adding System Setting to allow MAPIMAIL(DBMAIL) to pass
-- sender info to the SP
-- b012_015_041410c
-- 
-- 7     11/04/03 11:11p Bridgitte_perry
-- Scopus 46916: Change mail SPs to allow for more recipients and other.
-- dev:rgb
-- aka007078d
-- 
-- 6     11/14/02 10:33a John_mcshane
-- DBA: JAM
-- DEV: Raleigh_Zong
-- Feature 1003816: Add Carbon Copy and Blind Carbon Copy receipients to
-- procedure.
-- 
-- 5     5/16/02 9:50a John_mcshane
-- DBA: JAM
-- DEV: Raleigh Zong
-- Feature 12019: Rewrote p21_sp_send_mail for feature. Also added the
-- following  stored procedures for email
--        p21_sp_send_cdontsmail.sql is for SMTP on Windows NT 4.0
--        p21_sp_send_cdosysmail.sql is for SMTP on Windows 2000
--        p21_sp_send_smtpmail.sql is the one to encapsulate the above two
--        p21_sp_send_mapimail.sql is for SQL Mail or MAPI
-- 
-- 3     10/16/01 9:10a John_mcshane
-- DBA: JAM
-- DEV: ROBERTO GOMEZ
-- F1081 - p21_sp_send_mail - remove @no_output = 'TRUE' 
-- 
-- 2     9/26/01 1:45p John_mcshane
-- DBA:JAM
-- DEV: ROBERTO GOMEZ
-- Feature 1081 - Extra argument @ac1_CallFromWithinMailBO for
-- p21_sp_send_mail 
-- 
-- 1     8/29/01 8:14a John_mcshane
-- DBA: JAM
-- DEV: ROBERTO GOMEZ
-- F1081 - Create p21_sp_send_mail.
-- Purpose: Send mail from within CommerceCenter (CC).
-- Author: Roberto Gomez
-- Revision:
-- RGB - 09/18/01 - F1081 - Added extra argument so this procedure can decide
--	weather the error handling when an Email cannot be sent successfully is done here
--	or n_cst_mail will take care of it. This SP should only handle errors itself when
--	not called using n_cst_mail. if called from script through n_cst_mail then 
--	the BO will automatically handle failures.
-- RGB - 08/28/01 - F1081 - Initial version.


