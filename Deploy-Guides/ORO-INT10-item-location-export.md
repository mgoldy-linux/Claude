# Deployment Guide — ORO_INT10 P21 to Oro Item Location Detail export

> **Update 2026-11-18 - documentation:** one-page Confluence draft "P21 to Oro Item Location Export" (private, Business Apps, not published). Daily-vs-monthly wording and the Prod task registration still need confirming.
>
> DRAFT, v1.1 of Matt's requirements. Columns may still change; run frequency (daily vs monthly) undecided.

## Artifact(s)
- `C:\PowerShell-Scripts\Export-SQL\Export-ItemLocationSftp.ps1` — runs the item/location SELECT (`inv_mast` + `inv_mast_ud` + `inv_loc`), streams `item_location_settings_export_YYYY_MM_DDThhmmss.csv`, SFTPs it, backs up the sent file
- `C:\PowerShell-Scripts\Export-SQL\New-ItemLocationExportFolders.ps1` — creates `D:\ItemLocationExport\<Env>\{logs,out,scripts,secure,sent}` on ASWEB1
- Columns (v1.1): `P21_Inv_Mast_UID,P21_Location_ID,P21_Base_UOM,Stockable,Sellable,Discontinued,Delete,Standard_Cost`. Filter: header not deleted, `inv_mast_ud.pim_id IS NOT NULL` (Catsy ID), `class_id4` in ACTIVE/DISCONT/CUSTSPC/PHASEOUT.
- Ticket: none yet (requirements doc `Documents\Ecomm\ORO_INT10 REQ P21 to Oro Item Location Detail 1.1.docx`, Matt Munson). No SQL object is created (read-only).

## Target environments
Dev = Play, Sandbox = Play, Stage = Training, Prod = Prod (same map as the rep export). Task runs on ASWEB1 as SYSTEM.

## Dependencies & deploy order
Status on ASWEB1 (11/9): steps 1-7 done for Dev, Sandbox and Stage (tasks Ready, manual runs OK); Prod set up and a manual run uploaded, but the Prod task registration is not confirmed.
1. SFTP folder: Dev = `/Dev/P21ItemLocationDetail/` (Matt, 10/27). Sandbox/Stage/Prod assumed to use the same folder name under their env — NOT confirmed.
2. For Sandbox/Stage/Prod run `Initialize-ItemLocationExportEnv.ps1 -Environment <...> -ScriptSource <folder holding the export script> [-WhatIf]` (elevated): it does steps 2-4 and the key copy/lock of step 3 in one pass (source key opened to Administrators only during the copy and always restored). For Dev the folders came from `New-ItemLocationExportFolders.ps1` (default root `D:\ItemLocationExport`), then `Unblock-File`.
3. Copy `orosvc.cred` from `D:\SalesRepExport\<Env>` (machine DPAPI; copies normally). Copy key + `known_hosts` to `<Env>\scripts\.ssh`: elevated `takeown /f <src> /a`, temporary `icacls <src> /grant '*S-1-5-32-544:(R)'`, copy, **remove the grant from the source** (the live rep-export tasks use it), then `takeown /a` + `/inheritance:r` + `/grant:r '*S-1-5-18:(R)'` on the copy.
4. Script into `<Env>\scripts` (an ISE paste adds a BOM — harmless; compare hashes against the repo file with a BOM prepended).
5. Dry run `-SkipUpload` as yourself (OK on PS 5.1: 2,142,452 rows, ~40 s).
6. The real upload must run as SYSTEM (the key is SYSTEM-only): one-time task `ItemLocation_Dev_TEST` whose action is `cmd.exe /c powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...\Export-ItemLocationSftp.ps1 -Instance Play-Dev -BaseDir D:\ItemLocationExport\Dev -SqlCredFile ...\orosvc.cred -KeyPath ...\scripts\.ssh\id_rsa -SftpUser SalesRepExport -UseTempName > ...\task-test-output.txt 2>&1`. Read the output file once; **never `Get-Content <log> -Wait`** (it locks the log and the script dies). Worked 10/27 12:01. Unregister the test task afterwards.
7. Register the real per-env task with `Register-ItemLocationExportTask.ps1 -Environment <Dev|Sandbox|Stage|Prod>` (elevated 5.1; `-WhatIf` first; `-Schedule Monthly -DayOfMonth 1` for monthly; `-Force` to change an existing task). Lives in `\MindHARBOR\ItemLocationSync\` (folder created by Matt); name `P21_<Play|Training|Prod>_to_Oro_<Env>_ItemLocation_Sync`; SYSTEM/Highest; default times Dev 03:00, Sandbox 03:10, Stage 03:20, Prod 04:00 (avoid 02:00-02:30 rep exports and Prod's 03:30 quote job). **Dev registered and run by hand 11/6 11:59: 2,525,751 rows, upload OK.** The automatic 03:00 run is not yet verified. Prod only with Matt's approval and `-ConfirmProd` (the guard also applies to `-WhatIf`: preview with both switches). `-Environment` takes Dev (not Play).
Oro-side import must be ready (Matt / Oro).

## Backward-compat notes
New interface, nothing existing changes.

## Verification
- Play 10/27 (v1.1): 2,142,452 rows, 58.1 MB; 16 eligible items lack a pim_id; **105,741 rows have standard_cost = 0** (open question for Matt); 0 duplicate item/location pairs; flags all Y/N.
- ASWEB1 (PS 5.1, orosvc, SYSTEM task): upload to `/Dev/P21ItemLocationDetail/` OK on attempt 1, remote size 60,915,904 bytes = local, backup kept in `sent\Play-Dev`.
- Task run 11/6 (manual start of the registered task): 2,525,751 rows, 68.7 MB, 72,010,492 B size check OK, failures=0.
- Manual runs 11/9: Sandbox 2,525,751 rows (SHA256 same as the Dev run 11/6), Stage 2,241,555, **Prod 2,528,062 rows / 72,054,457 B**, all uploaded with the size check OK, failures=0. /Sandbox, /Stage, /Prod `P21ItemLocationDetail` folders exist.
- Not done: confirmation that the Prod task is registered; the automatic scheduled runs; Oro reading the file; the `class_id4` filter's logical reads/CPU from the plan-cache DMVs; any Prod run.

## Rollback
Disable/delete the scheduled task (`Unregister-ScheduledTask -TaskPath \MindHARBOR\ItemLocationSync\ -TaskName <name> -Confirm:$false`); files are outbound only (remove the file from the SFTP folder if Oro should not pick it up). Nothing in P21 is written.
