# Deployment Guide — ORO_INT10 P21 to Oro Item Location Detail export

> DRAFT. Requirements doc v1.0 is still in review; columns may change and on-hand inventory may be added.

## Artifact(s)
- `C:\PowerShell-Scripts\Export-SQL\Export-ItemLocationSftp.ps1` — script: runs the item/location SELECT, streams `item_location_settings_export_YYYY_MM_DDThhmmss.csv`, SFTPs it, backs up the sent file
- `C:\PowerShell-Scripts\Export-SQL\New-ItemLocationExportFolders.ps1` — creates `D:\ItemLocationExport\<Env>\{logs,out,scripts,secure,sent}` on ASWEB1
- Ticket: none yet (requirements doc `Documents\Ecomm\ORO_INT10 REQ P21 to Oro Item Location Detail 1.0.docx`, author Matt Munson)
- No SQL object is created: the SELECT is inline (read-only on `inv_mast` + `inv_loc`).

## Target environments
Dev = Play, Sandbox = Play, Stage = Training, Prod = Prod (same map as the rep export). Task runs on ASWEB1 as SYSTEM.

## Dependencies & deploy order
1. Matt supplies the SFTP folders (placeholders in the script: `/<Env>/ItemLocationImport/`) and confirms the Serv-U user (default `SalesRepExport` may not be allowed to write them).
2. `New-ItemLocationExportFolders.ps1 -WhatIf`, then for real with `-CopyScripts ... -LockSecure`; `Unblock-File` the copies.
3. Copy `orosvc.cred`, the key and `known_hosts` (key under `<Env>\scripts\.ssh`, SYSTEM-only ACL, owner Administrators — see feedback_scheduled_task_as_system_dpapi_openssh_key).
4. Dry run `-SkipUpload` on ASWEB1 (PS 5.1 — only tested in pwsh 7 so far), then a real run to Dev, then Stage, Sandbox. Prod only after Matt approves and with `-ConfirmProd`.
5. Register the per-env scheduled task (model: `Register-SalesRepExportTask.ps1`).
Oro-side import must be ready (Matt / Oro). Asked of Oro: can it take a ~2M-row / ~55 MB file, or should we send deltas.

## Backward-compat notes
New interface, nothing existing changes.

## Verification
- Play dry run 10/26: 2,142,913 rows, 55 MB, 27 s; header `P21_Inv_Mast_UID,P21_Location_ID,Stockable,Sellable,Discontinued,Delete,Product_Group`; 0 duplicate pairs; all flags Y/N.
- Still to do: row-count/EXCEPT check vs a Prod run, logical reads/CPU of the `class_id4` filter from the plan-cache DMVs (not measured), size check on a real upload.

## Rollback
Disable/delete the scheduled task; files are outbound only (remove the file from the SFTP folder if Oro should not pick it up). Nothing in P21 is written.
