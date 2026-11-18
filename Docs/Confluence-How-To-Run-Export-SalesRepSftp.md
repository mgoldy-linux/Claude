# How to run Export-SalesRepSftp.ps1

## What this page covers

How to run the sales rep export by hand on ASWEB1: a safe test run that uploads nothing, a real run that sends a file to Oro, and how to check the result. To understand how the whole export works, or to set up a scheduled task for a new environment, see the setup page.

## Before you start

- Work on **ASWEB1**, in **Windows PowerShell opened as administrator** (right-click > Run as administrator). The encrypted SQL login file can only be read from an elevated shell. A normal shell fails with "Access denied".
- Know which environment you are working on. Each one has its own folder and its own copy of the script:
  - **Dev** - folder `D:\SalesRepExport\Dev`, instance `Play-Dev`
  - **Sandbox** - folder `D:\SalesRepExport\Sandbox`, instance `Play-Sandbox`
  - **Stage** - folder `D:\SalesRepExport\Stage`, instance `Training-Stage`
  - **Prod** - folder `D:\SalesRepExport\Prod`, instance `Prod-Prod`
- Paste one command at a time. Do not paste explanatory text into PowerShell.

## Option 1: Test run (nothing is uploaded)

`-SkipUpload` builds the CSV file and the exceptions list on the server and sends nothing. It is always safe, and it is the right way to check a change.

Replace `Stage` and `Training-Stage` with your environment's folder and instance:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "D:\SalesRepExport\Stage\scripts\Export-SalesRepSftp.ps1" -Instance Training-Stage -BaseDir D:\SalesRepExport\Stage -KeyPath D:\SalesRepExport\Stage\scripts\.ssh\id_rsa -SqlCredFile D:\SalesRepExport\Stage\orosvc.cred -SftpUser SalesRepExport -UseTempName -IgnoreDeleteFlag -SkipUpload
```

Notes:
- The line must start with `powershell.exe`. If you paste only the arguments, PowerShell says the term `-NoProfile` is not recognized.
- `-IgnoreDeleteFlag` is for the lower environments only (Dev, Sandbox, Stage). Their user delete flags are stale after a refresh. Leave it off for Prod, which refuses it.
- The Prod instance also needs `-ConfirmProd` to upload, but not for a test run.

The files are written to `D:\SalesRepExport\<Env>\out\<instance>\`: the CSV (`sales_rep_export_<date>T<time>.csv`) and a separate exceptions file.

## Option 2: Real run (uploads a file to Oro)

Do not run the script directly to send a file. Start the environment's **scheduled task** instead, so the real run uses the same account and arguments as the nightly run.

1. Tell the Oro contact first if it is Stage or Prod. The file lands in their import folder and is picked up automatically.
2. Open **Task Scheduler**, go to `\MindHARBOR\SalesRepSync\`, right-click the environment's task and choose **Run**. Or in the elevated PowerShell:

```powershell
Start-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>'
```

Task Manager does not start a task, only Task Scheduler does. To see the task names:

```powershell
Get-ScheduledTask -TaskPath '\MindHARBOR\SalesRepSync\' | Select-Object TaskName, State
```

## How to check the result

1. Wait about 30 seconds, then open the newest log in `D:\SalesRepExport\<Env>\logs\<instance>\`. Read it once. **Do not** follow it live with `Get-Content -Wait`, because that locks the file the script is writing.

```powershell
Get-ChildItem D:\SalesRepExport\Stage\logs\Training-Stage | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object { Get-Content $_.FullName -Tail 25 }
```

2. A good run shows these lines:
   - `rows=` about the number of active customers
   - `with>=1 rep=` most of those customers
   - `rep columns=` how wide the file is (the most reps any one customer has)
   - `SFTP size check OK`: the script listed the file on the server and the byte size matched
   - `failures=0`
3. Check the task's own result. It should be `0`:

```powershell
(Get-ScheduledTaskInfo -TaskPath '\MindHARBOR\SalesRepSync\' -TaskName '<task name>').LastTaskResult
```

4. Compare the file in `D:\SalesRepExport\<Env>\sent\<instance>\` with the previous night's. A file far smaller than usual means something is wrong. Do not assume success because the task ended.

## What the exceptions file means

The exceptions file lists reps the export could not turn into a username. Nothing is silently dropped.
- **NO_USERS_UD:** the rep has no login that carries their rep id.
- **NO_ELIGIBLE_USER:** logins exist, but all are deleted or marked with `**` (departed or misspelled).
- **OVER_MAX_USERS:** only appears if a column limit was set.

The customer stays in the file with blank rep columns. Fix the login in P21 (User Maintenance, Salesrep ID), and the next run picks it up.

## If something goes wrong

- **"Access denied" on the `.cred` file:** the shell is not elevated.
- **"SQL credential file not found":** that environment's folder is missing its `orosvc.cred` file.
- **The file is much smaller than usual:** the environment's script copy is old, or the stored procedure is old or missing in that source database. Compare the script hashes across all four folders:

```powershell
Get-FileHash D:\SalesRepExport\*\scripts\Export-SalesRepSftp.ps1 | Select-Object Hash, Path
```

  All four must match. A lower-environment log with no `LOWER ENV ... instance default` line is a sign of an old copy.
- **Prod will not upload:** the Prod task needs `-ConfirmProd`.
- **The task ran an hour early:** the trigger carries a UTC offset. See the setup page.

*Owner: Business Applications.*
