# How to run Export-SalesRepSftp.ps1 and set up the scheduled task for each Oro environment

## Overview

**Why it exists:** Oro (our online ordering platform) needs to know which sales rep logins are assigned to each customer, so each rep can see their own customers. P21 is the source of that assignment. This process copies it to Oro every night.

**How it works, end to end**
1. A scheduled task on ASWEB1 starts at night, one task for each Oro environment (Dev, Sandbox, Stage, Prod).
2. The task runs `Export-SalesRepSftp.ps1`, which calls the P21 stored procedure `dbo.asi_proc_sales_rep_export`.
3. The procedure returns one row per active customer: the P21 Customer ID plus the usernames of the reps assigned to it. It also returns an exceptions list for anything it could not resolve.
4. The script writes the rows to a CSV file and uploads it by SFTP to that environment's Oro folder, where Oro picks it up.
5. The script keeps a backup copy of every file it sent (90 days) and writes a log.

**Where it runs:** ASWEB1, under the SYSTEM account, in Windows PowerShell 5.1. Nothing is installed; it uses the built-in `sftp.exe`.

**Use this page to:** understand how the export works, change it, or set up the task for a new environment.

---

## 1. The four environments

| Oro env | Task name pattern | P21 source database | SFTP folder | Time | Instance name |
|---|---|---|---|---|---|
| Dev | `P21_Play_to_Oro_Dev_SalesRep_Sync` | P21Play | `/Dev/SalesRepImport/` | 02:00 | `Play-Dev` |
| Sandbox | `P21_Play_to_Oro_Sandbox_SalesRep_Sync` | P21Play | `/Sandbox/SalesRepImport/` | 02:10 | `Play-Sandbox` |
| Stage | `P21_Training_to_Oro_Stage_SalesRep_Sync` | P21Training | `/Stage/SalesRepImport/` | 02:20 | `Training-Stage` |
| Prod | `P21_Prod_to_Oro_Prod_SalesRep_Sync` | P21 (Prod) | `/Prod/SalesRepImport/` | 02:30 | `Prod-Prod` |

All tasks live in the Task Scheduler folder `\MindHARBOR\SalesRepSync\` and run as SYSTEM. (Confirm the exact task names with `Get-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\'`; the pattern above is the convention.)

SFTP: host `ftp.allsurfaces.com`, port 22, user `SalesRepExport`, **key-only** login (no password).

## 2. Folder layout (one set per environment)

```
D:\SalesRepExport\<Env>\
    scripts\Export-SalesRepSftp.ps1      <- its OWN copy of the script
    scripts\.ssh\id_rsa                  <- private key (SYSTEM only)
    orosvc.cred                          <- encrypted SQL login (see step 4)
    out\<instance>\                      files built but NOT sent (dry runs, failed uploads)
    sent\<instance>\                     backup of every file that was sent
    logs\<instance>\                     run log, one per month
```

`New-SalesRepExportFolders.ps1` creates the folders for all four environments (safe to re-run; it never overwrites or deletes).

## 3. The script and its parameters

| Parameter | Meaning |
|---|---|
| `-Instance` | **Required.** `Play-Dev`, `Play-Sandbox`, `Training-Stage` or `Prod-Prod`. No default, so nothing hits Prod by accident. |
| `-BaseDir` | The environment folder, e.g. `D:\SalesRepExport\Stage` |
| `-KeyPath` | Full path to the private key |
| `-SqlCredFile` | Encrypted SQL credential file for the `orosvc` login |
| `-SftpUser` | `SalesRepExport` |
| `-UseTempName` | Upload as `<name>.part`, then rename, so Oro never picks up a half-written file |
| `-SkipUpload` | **Dry run.** Builds the CSV and the exceptions list locally and uploads nothing. Always safe. |
| `-IgnoreDeleteFlag` | Lower environments only: treat logins flagged deleted as eligible (Play and Training delete flags are stale after a refresh). Refused for Prod. |
| `-ConfirmProd` | Required to upload for `Prod-Prod`. |

Lower environments (`Play-Dev`, `Play-Sandbox`, `Training-Stage`) already default to ignoring delete flags; the log shows `LOWER ENV ... instance default`.

## 4. One-time setup for an environment

Do these in an **elevated** PowerShell (Run as administrator) on ASWEB1. Paste one command at a time.

1. **Folders:** run `New-SalesRepExportFolders.ps1` (add `-Environment <Env>` for one environment, `-CopyScripts <folder>` to copy the script in).
2. **Script:** put a copy of `Export-SalesRepSftp.ps1` in `D:\SalesRepExport\<Env>\scripts\`. Every environment has its own copy, and **all four must be identical** - see "Keep the copies identical" below.
3. **SSH key:** copy the private key to `D:\SalesRepExport\<Env>\scripts\.ssh\id_rsa`, then lock it so only SYSTEM can read it:
   ```
   takeown /f "D:\SalesRepExport\<Env>\scripts\.ssh\id_rsa" /a
   icacls "D:\SalesRepExport\<Env>\scripts\.ssh\id_rsa" /inheritance:r /grant:r "SYSTEM:(R)"
   ```
   Explorer will then say "File Access Denied" on the key - that is expected. Copy keys with PowerShell `Copy-Item`, not Explorer.
4. **SQL credential:** run `New-SalesRepSqlCredential.ps1 -Path D:\SalesRepExport\<Env>\orosvc.cred`. Type the `orosvc` password at the prompt. It is encrypted with the machine key so the SYSTEM task can open it, and the file is locked to SYSTEM and Administrators. **Never put the password in a script, chat, ticket or the repo.** Reading this file also needs an elevated shell.
5. **Proc:** `dbo.asi_proc_sales_rep_export` must exist in the source database (P21Play, P21Training, P21). Create it from `SQL-Schema\CREATE-OR-ALTER-PROC-asi_proc_sales_rep_export.sql`. Re-run that file on every database whenever the proc changes.
6. **First connection:** run the script once interactively so the SFTP server's host key is saved for the account that runs it (the task uses BatchMode, which refuses unknown hosts).
7. **Dry run:** see section 5. Only register the task after a clean dry run.

## 5. Dry run (no upload)

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "D:\SalesRepExport\<Env>\scripts\Export-SalesRepSftp.ps1" -Instance <Instance> -BaseDir D:\SalesRepExport\<Env> -KeyPath D:\SalesRepExport\<Env>\scripts\.ssh\id_rsa -SqlCredFile D:\SalesRepExport\<Env>\orosvc.cred -SftpUser SalesRepExport -UseTempName -SkipUpload
```

For lower environments add `-IgnoreDeleteFlag` if the task has it. The command must begin with `powershell.exe`. Then read the newest log in `D:\SalesRepExport\<Env>\logs\<instance>\` **once** (do not use `Get-Content -Wait`; it locks the log the script is writing). Check:
- `rows=` is about the number of active customers
- `with>=1 rep=` is most of them, and `rep columns=` is the width
- `failures=0`

The CSV and a separate exceptions file are in `out\<instance>\`.

## 6. Register the scheduled task

Elevated PowerShell. Example for **Stage**; change the task name, script paths, `-Instance`, and time for the others:

```powershell
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File "D:\SalesRepExport\Stage\scripts\Export-SalesRepSftp.ps1" -Instance Training-Stage -BaseDir D:\SalesRepExport\Stage -KeyPath D:\SalesRepExport\Stage\scripts\.ssh\id_rsa -SqlCredFile D:\SalesRepExport\Stage\orosvc.cred -SftpUser SalesRepExport -UseTempName -IgnoreDeleteFlag'
$t = New-ScheduledTaskTrigger -Daily -At '02:20'
$p = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$s = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1)
Register-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName 'P21_Training_to_Oro_Stage_SalesRep_Sync' -Action $a -Trigger $t -Principal $p -Settings $s
```

Per environment:

| Environment | `-Instance` | Time | Extra arguments |
|---|---|---|---|
| Dev | `Play-Dev` | `02:00` | `-IgnoreDeleteFlag` |
| Sandbox | `Play-Sandbox` | `02:10` | `-IgnoreDeleteFlag` |
| Stage | `Training-Stage` | `02:20` | `-IgnoreDeleteFlag` |
| Prod | `Prod-Prod` | `02:30` | `-ConfirmProd`. **Never** `-IgnoreDeleteFlag` for Prod. |

(`Register-SalesRepExportTask.ps1 -Environment <Env>` does the same in one command, with checks that the key, credential and script exist.)

**Check the trigger time.** A task imported or moved between folders can carry a fixed UTC offset, so Task Scheduler shows 2:00 AM but it runs at 1:00 AM. Confirm with:

```powershell
(Get-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>').Triggers[0].StartBoundary
```

It should show the local time with no `-06:00`/`-05:00` suffix. If it does, reset it: `Set-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>' -Trigger (New-ScheduledTaskTrigger -Daily -At '02:20')`.

## 7. Run a task now, and check it worked

- Start it from Task Scheduler (right-click > Run), or: `Start-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>'`. Task Manager does not start a task.
- **This uploads a real file** (the scheduled tasks have no `-SkipUpload`). Tell the Oro contact first when it is Stage or Prod.
- Wait about 30 seconds, then read the newest log once. A good run shows `SFTP size check OK` (the script lists the remote file and compares its byte size) and `failures=0`.
- Check the task result: `(Get-ScheduledTaskInfo -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>').LastTaskResult` should be `0`.
- A file in `sent\<instance>\` is the backup of what was uploaded; compare its size with the previous night's.

## 8. Keep the copies identical

Each environment has its own copy of the script, so they can silently drift. An out-of-date copy can quietly produce a much smaller file (most customers with no rep) while still reporting success. After any script change, copy the new version to all four folders and compare:

```powershell
Get-FileHash D:\SalesRepExport\*\scripts\Export-SalesRepSftp.ps1 | Select-Object Hash, Path
```

All four hashes must match. A quick tell for an old copy: no `LOWER ENV ... instance default` line in a lower-environment log.

## 9. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| "Access denied" reading the `.cred` | You are not elevated. Open PowerShell as administrator. |
| "SQL credential file not found" | The environment folder is missing its own `orosvc.cred` (step 4). |
| "File Access Denied" on the key in Explorer | Expected; the key is SYSTEM only. Use PowerShell `Copy-Item`. |
| Command fails: "term '-NoProfile' is not recognized" | The pasted line must start with `powershell.exe`. |
| Prod refuses to upload | Add `-ConfirmProd`. |
| Prod/Stage file is far smaller than usual | Old script copy (section 8), or the proc is missing/old in that source database. |
| Task shows 2:00 AM but ran at 1:00 AM | Trigger UTC offset (section 6). |

## 10. Business rules built into the proc (for reference)

- Only active customers with a live "Oro User" contact are exported. House, placeholder and RSM accounts are excluded; employee customers are included; customers with no rep are included with blank columns.
- Commission classes in the Board and Surfacing divisions are not exported.
- Logins whose `users.name` contains `**` (departed or misspelled markers) are never exported.
- A rep with no eligible login appears in the exceptions file (`NO_USERS_UD`, `NO_ELIGIBLE_USER`) instead of being dropped silently.
- The CSV is unquoted, UTF-8 with no BOM, CRLF line endings. Columns: `P21 Customer ID`, then `Assigned Sales Representatives N Username`. The width is the largest number of users any customer has, so it can change from day to day.

*Owner: Business Applications. Script source: PowerShell-Scripts repository, `Export-SQL\`.*
