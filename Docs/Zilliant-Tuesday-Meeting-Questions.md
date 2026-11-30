# Zilliant Integration - Questions for Tuesday meeting

Started 2026-11-11. Focus per Jossy: **Integration**. Sources: Confluence ALLSURF "Install & Operations Guide"
and "Integration Audit"; Tracy Wendt weekly status emails (Inbox > Projects > Pricing, latest 11/4/26).
Items marked (unverified) are my inference, not confirmed with Zilliant.

## What we already know
- Sync service: `P21ToZilliantSync-<ENV>` (self-contained .NET 10 Windows service, Hangfire). Releases come from Azure
  Artifacts feed `Releases`, package `p21-zilliant-sync`, project `Zilliant`, org `AllSurfaces`.
- Environments: Dev = P21Dev; UAT = P21BusinessRules (BRR). **No Prod sync connection yet.** Some DynaChanges and
  views already exist in Prod.
- Integration DBs on `P21Dev.allsurfaces.com`: `ZilliantDev` (stg.PriceChangeAudit 1,244 rows) and `ZilliantQA`
  (3,595 rows). Audit table schema is `stg` (the doc's example queries say `dbo`). `stg` = staging (unverified).
- Audit covers Zilliant -> P21 API request attempts only; no retention/cleanup; OldPayload unused (no before/after).
- ImportStatus: 0 Pending, 1 InProgress, 2 Success, 3 Failed, 4 DeadLetter.
- Project status 11/4: go-live date TBD; blocked on RSM/ROM approval requirements; First-of-Library auto-sequencing
  testable from 11/9; Price Manager UAT (no approvals) from 11/9; end-to-end UAT timing TBD. Original plan: UAT 11/17,
  go-live 11/24, hypercare to 12/22.

## Environments and hosting
1. Which sync instance + database goes with each environment? Likely Dev -> `ZilliantDev`, UAT (BRR) -> `ZilliantQA`
   (unverified - DB says QA, sync label says UAT). Which VM(s) host the services? Ports per environment (guide's
   table is blank for UAT/PROD)?
2. When is the first Prod connection planned - before or after the P21 2026.1 upgrade?
3. Where will the Prod staging DB live, and who owns backups and growth monitoring?
4. Inventory of what is already in Prod (DynaChanges, views): does it match what Zilliant expects? Which Prod
   changes are still to be enabled (Global Price Level Name R rows - plan was System Admin on R 3056 + 2050, then
   recycle) and who approves?

## P21 upgrade (2021.1 -> 2026.1, target Spring 2027)
5. Which P21 token endpoint does the sync call? v1 `/api/security/token` is removed at 2026.1. Build Prod on the V2
   flow from day one? Which release/date?
6. Does the sync use only the Transaction API (`/uiserver0/api/v2/transaction`) or also direct SQL? Which tables and
   views does it read (e.g. `asi_view_zilliant_customer`)? We need the list to re-verify after the DB conversion.
7. Can Zilliant/SoftServe test against our P21Upgrade environment before Prod?
8. Rollback: if P21 rolls back, how is the sync repointed (base URL in appsettings.json)?

## Operations and support
9. Who monitors Failed/DeadLetter rows in `stg.PriceChangeAudit` after go-live - us or SoftServe? Alerting (Seq,
   Hangfire dashboard) - who gets notified?
10. Retry and dead-letter behavior: how do we reprocess a DeadLetter record?
11. Retention plan for the audit table (no cleanup today); expected growth?
12. 10/19 BRR sync timeouts (POSTs to `/uiserver0/api/v2/transaction` ran the full 180 s, no response) - was a cause
    found? Oleksandr was to send the exact failing request.
13. Does the sync write Global Price Level Name on its own (Price Page / Price Book)? Dev + BRR enabled, Prod
    read-only.
14. P21 -> Zilliant traffic and manual P21 changes are not audited - how is that tracked?

## Security and credentials
15. API passwords are plain text in appsettings.json - Key Vault or other secret option? Rotate the Zilliant service
    password (exposed 10/19).
16. Separate P21 service account per environment? `ZILLIANTAPISVC-DEV` exists only on Dev and BRR; Prod account to be
    created (who, which role; verify `seq_USER` counter after the insert).

## From the project status (Tracy Wendt)
17. RSM/ROM approval decision: when, and does the approval workflow live in Zilliant, P21, or the integration? Does it
    change what the sync sends to P21?
18. Revised go-live date, and is hypercare still 4 weeks (10/28 scenario cut it to 2)?
19. Will end-to-end UAT use BRR + `ZilliantQA`? Data cleanup and First-of-Library test data are being pushed to
    business rules (BRR) - does that change under the sync?
20. First-of-Library proof "in P21 Prod": what goes to Prod and when? Known blockers: B2B, EDI, qty breaks, Quote Tool.
21. SoftServe -> ASI technical handoff meetings (#1 listed as 11/30, likely a typo): are we invited? What is covered
    (runbook, support model, monitoring)?
22. Who covers P21-side issues during hypercare?
23. Current Price comparison report (independent contractor) - does it need data or access from IT?
24. Zilliant is being rebranded "Compass" for rollout - any impact on names/URLs/service accounts?

## From the handoff call transcript (Oleksandr Barabanov, SoftServe) - `Documents\Zilliant\handoff-transcript.txt`
Transcript ends ~47:30 (mid-sentence); the video may run longer. Review these timestamps: ~17:40-26:00 (the 4 Azure
DevOps pipelines), 26:00-27:00 (Prod pipeline), 27:00-33:50 (Library vs Key Vault, Dev vs UAT config),
33:55-47:30 (data flow, retries), 0:30-9:00 (Seq, alerts, email relay).

What was said:
- Pipelines: (1) build + test (automatic, ~400 unit tests + integration tests); (2) deploy to Dev (automatic on merged
  PR to master: stop service, back up old version, install, start); (3) deploy to UAT (manual; copy the pipeline with a
  new name/environment to create another environment; 2 checkboxes create/reuse the Windows service user);
  (4) rollback (redeploy any previously deployed version).
- Dev reads appsettings.json directly in `C:\Program Files\DataExchange` (no replacement). UAT overwrites values from
  the Azure DevOps Library. Repo appsettings.json has no secrets (template). No code differences between
  environments, config only.
- Azure Key Vault: endpoint + tenant ID + client ID + client secret override all local settings; nested keys use `__`
  in place of `:`.
- Failure handling: P21 -> staging copy is delta by last sync date; failed records are re-pushed. Zilliant import:
  CSV entity import for more than 1,000 records, batch importer for fewer (configurable). Zilliant outage = whole job
  restarts; Hangfire retries 0, 2 min, 30 min, 1 h, 2 h ... up to ~24 h, then Failed. Most failures are P21-side API
  restrictions (e.g. Manufacturer Group ID cannot be set when a discount group is set) -> dead letter.
- Hangfire is open source (no license). Only app internals doc is the repo README. A Postman collection and API
  handbook exist on Confluence for the Zilliant entities (Power BI use).

New questions:
25. Key Vault: when does Oleksandr add the Key Vault properties to the UAT pipeline, and who updates the Library?
26. UAT vs Prod: Jossy expects today's UAT to become Production; Yevhen suggested a separate Prod pipeline. Decision?
27. The pipeline integration tests create a price page in P21 and sync it to a real Zilliant environment: which P21
    environment/account do they use, and how are the test price pages cleaned up? (Could relate to the 10/19 timeouts.)
28. Who on our side has Azure DevOps pipeline and environment permissions?
29. Retry limit and attempt count: where are they set in appsettings, and what are the values?
30. Who owns the Seq login (Jossy thinks Tony set it up) and the alert recipients? Oleksandr's email is on the alerts
    until the project ends; Jossy wants All Surfaces addresses (both Dev and UAT use the All Surfaces SMTP relay).
31. Can SoftServe share a list of P21 API field restrictions that cause dead letters?
32. No document describes the .NET application internals - only the repo README. Will SoftServe add one?
33. Is the rest of the handoff (after 47:30) recorded/transcribed? Is a second handoff session planned?

## From Confluence: "Deploying from Azure DevOps", "Azure KeyVault", "Assumptions, Issues, Limitations" (read 11/11)
Facts: UAT pipeline (azure-pipelines-uat.yml) is manual-only, does no build; promotes a chosen "Deploy to DEV" run to
`C:\Program Files\DataExchange-UAT` / `P21ToZilliantSync-UAT` on the SAME host as Dev (`ASZILAPI01-DEV`). Wipes the
folder every run, keeps last 5 versions in `<appPath>_versions`. Values patched from Library groups `UAT-AppSettings`
(non-secret) and `UAT-Secrets`. Checkboxes: Recreate service; Add "Log on as a service" role. New env (Prod) = Azure
DevOps Environment + Approvals + `PROD-AppSettings`/`PROD-Secrets` + copied YAML. Key Vault: App registration + client
secret, vault roles (Secrets Officer for editors, Secrets User for the app), Tenant/Client ID + secret as environment
variables.

Pipeline / Azure questions:
34. Prod pipeline: promote from a Dev build or from a successful UAT run? Same host as Dev/UAT (`ASZILAPI01-DEV`) or a
    separate one? The page leaves both undecided.
35. The Environment object for Prod needs Approvals - nothing in the pipeline pauses for sign-off today. Who approves
    Prod deployments on our side?
36. "Section 2" of the page flags a service-account discrepancy but does not spell it out. What is it, and which
    account runs `P21ToZilliantSync-UAT` (LocalSystem or a domain account)?
37. Key Vault: who owns Azure at All Surfaces (app registrations, Key Vault, role assignments)? Yevhen mentioned
    separate prod and non-prod vaults - do they exist? Who holds the client secret, and who rotates it?
38. Dev and UAT run on one host: what is the plan for Prod isolation (ports, accounts, disk)?
39. Restore: UAT deploys delete the folder. Confirm the `_versions` archive is the rollback path and that we know how to
    restore from it.

P21-side items raised by Zilliant/SoftServe (need an answer from us - check who owns each):
40. Hard-deleted P21 records are not removed by the incremental load: full refresh for Libraries/Books/Pages, or delete
    logic? (7/2, to be discussed with All Surfaces)
41. `customer_id` is varchar(12) in P21 but integer in Zilliant: non-numeric IDs would break Segment Manager. Did Jossy
    answer (Tsvetina's action)? Are there non-numeric customer IDs in Prod?
42. Manufacturer ID duplicates and NULL names (e.g. MAP / Mapei Corp.): P21 cleanup request to Jossy (8/10) - status?
43. Global Strategic Price pages missing StrategicPriceType and GPLName (9/2, Jossy/Evan) - status?
44. Price Page status: 704 Active / 700 Deleted; about half of Price Page rows are Deleted. Does Zilliant need the
    deleted/expired rows? ProductDeleteFlag = Yes items still have active price pages - what should happen?
45. Transaction data loads from 1/1/2024: fixed cutoff or rolling window? Archive or remove older data? (9/28)
46. `LockedSalesPersonID` has no P21 invoice_line source: open mapping question for Jossy (7/15).
47. Mass Update ignores Filter Sets (Zilliant bug PES-7045); ALLSURF-617 "restrict records on Publish by user
    visibility" is open - impact for RSM/ROM approvals (ties to question 17).
48. numeric(19,8) vs (19,9): agreed 8/20 as long as no rounded data goes back to P21 - make sure nothing sends rounded
    prices back through the sync.

## From Confluence: "AppSettings configuration", "Logging", "Alerting" (read 11/11)
Answers to earlier questions:
- Q5 (token endpoint): ANSWERED - `AppSettings:Api:Endpoints:TokenUrlTemplate` = `/api/security/token/?username={username}&password={password}`
  (the v1 endpoint, with the password in the query string). It is a config value, but the 2026.1 V2 token flow may
  differ in shape (not just the URL) - confirm with Zilliant.
- Q6 (what the sync calls): ANSWERED - Transaction API v2: `/uiserver0/api/v2/transaction` (sync) and
  `/uiserver0/api/v2/transaction/async` (async, status polled at `...async?id={transactionId}`). Plus direct SQL
  reads of P21 (`P21ConnectionString`, SQL files in `sql/p21`).
- Q29 (retries): ANSWERED - `Staging:MaxTries` = 5 attempts per record before dead letter; `SqlRetryCount` 5;
  `HttpRetryCount` 5. (Hangfire job retries are separate.)
- Q12 (10/19 timeouts) - STRONG LEAD: `Api:UseSyncUpdateTransaction` = true and `Api:HttpTimeout` = 00:03:00 (180 s) =
  exactly the 180 s hangs we saw. Our notes say the sync endpoint hangs while async finishes (10/14 Dev). Defaults:
  `UpdateBatchSize` = 1, `TransactionTimeout` 5 min, poll 2 s -> 30 s.

Schedules (Hangfire server time zone): input jobs `0 2 * * *` (2 AM P21 -> staging -> Zilliant), output jobs `0 3 * * *`
(3 AM), sync-check job every minute. Zilliant: batch 200 (REST), >1,000 records = LEDS/EIS CSV path, HTTP timeout
20 min, import timeout 12 h, UPSERT. `StartDateFilter` 2024-01-01. Seq: UI `http://localhost:5341` on the Seq host;
dashboard "Overview" is re-provisioned every app start and needs a Seq API key (write + system permissions) stored
in Key Vault; alerts via Seq SMTP app. Seq alerts need an admin login.

New questions:
49. Can the UAT/Prod sync use the ASYNC transaction endpoint (`UseSyncUpdateTransaction = false`)? Our 10/14 and 10/19
    findings say sync hangs and async finishes. Who decides, and can we test it on BRR?
50. Is the 180 s `HttpTimeout` also what produced the 10/19 BRR hangs, i.e. did the BRR sync run with the sync endpoint
    and a 3-minute timeout? Compare with the failed rows in `stg.PriceChangeAudit` (ZilliantQA).
51. `UpdateBatchSize` = 1: one record per P21 transaction - is that intentional (it keeps a bad record from blocking
    others)? Impact on run time when volume grows?
52. The v1 token URL carries username and password in the query string: they end up in IIS logs, Seq, and anywhere
    URLs are logged. Can the token request be moved to headers (as our Postman request does) or to V2?
53. Schedules: input jobs at 2:00 AM, output at 3:00 AM. Do these collide with our nightly jobs (the DW restore starts
    ~2:05 AM; lower-env refreshes)? Which P21 database do the sync queries read - and on Prod, would it read the Prod
    database directly (load, locks, `NOLOCK` use)?
54. `AllowedHosts` = `*` and Hangfire dashboard on localhost only: is the dashboard restricted and who may open it
    (no auth is described)?
55. Does the Seq dashboard re-provisioning on every start need the Seq API key in each environment (UAT/Prod vault)?

## From Confluence: Functional Requirements > Change Log > "Customer-to-Level Approval Workflow" (read 11/11, edited that day)
This is SoftServe's requirements register and PROPOSED commercial split for the RSM/ROM approval change. It is a vendor
view and a negotiation topic (who pays for the change) - treat as sensitive, do not forward outside the team.
Facts: the Nov 9, 2026 baseline replaced the Oct 28 one (9 requirements vs 22). Original ALLSURF-412 was sequential
(Regional Manager then Operations Manager, approve-only); Evan's 7/21 description was conditional routing: Sales
Accounts -> RSM, House Accounts -> ROM, independent paths. Stories: ALLSURF-775 approval workflow, RSM and ROM separate
flows (In Progress, 3 MD, proposed 50/50 ASI/SoftServe); ALLSURF-774 user management updates (Open, 4 MD, proposed
90% All Surfaces); **ALLSURF-773 additional customer attributes integration = consume a NEW P21 Customer/Approver view
(Open, 2 MD, proposed 100% All Surfaces)**. The new view supplies Account Type and pre-resolved RSM/ROM per customer
(this is `asi_view_zilliant_customer`). Abandoned: 710, 742, 743, 744 (escalation, waiting time, Ops-region config).
Multi-territory defects (ALLSURF-662, 722): 11/11 update says no longer an issue because All Surfaces confirmed a customer
will have only ONE active territory, and SoftServe now fully reloads Customer x Territory inbound daily.
(The page has "2027" typos in places.)

New questions:
56. Ownership of the P21 Customer/Approver view (ALLSURF-773, 100% All Surfaces): who maintains the logic (RSM from
    users_ud.rsm_terr, ROM from ops_region, house account rules) and the view long term? Jossy to confirm.
57. "All Surfaces confirmed a customer has only ONE active territory" - is that actually true in P21 Prod? Check
    customer-territory data before it becomes a promise (read-only query).
58. Account Type: how is House Account vs Sales Account defined in our view, and does it match Zilliant's meaning
    (their routing sends House Accounts to ROM)?
59. Timeline impact: ALLSURF-773/774 are Open (4+2 MD) and 775 In Progress - what is the new go-live date and who
    resolves the cost split (Jossy/Tina, not IT)?
60. Escalation, waiting period and Ops-region config were abandoned: confirm with business that no timeout/escalation
    is expected (the view cannot provide it).

## From Tracy Wendt's 11/11 status email (read 11/18)
Facts: no plan-date change; RSM/ROM requirements aligned with SoftServe, impact to timing AND project cost being
evaluated (leadership meeting likely week of 11/16); approval functionality built/testable 11/20; SoftServe known-defect
fixes due 11/20; Price Manager UAT (no approvals) from ~11/13; PIQ/Reporting UAT through 11/13; first SoftServe-to-ASI
KT meeting 11/4; "Pilot Lite" go-live test group; Zilliant rebranding to Compass; internal review of SoftServe user
guides for transfer to ASI SOP; latest First-of-Library data pushed to BRR for UAT. Final UAT / go-live / hypercare = TBD.

New questions:
61. Cost impact of the RSM/ROM change: what did leadership decide, and does it change who owns ALLSURF-773/774/775?
62. What are the new Final UAT, go-live and hypercare dates now that 11/17 and 11/24 have passed?
63. "Pilot Lite": which users/branches, and who prepares their P21 data and Customer/Approver view rows?
64. Approval functionality is due 11/20: who deploys it to UAT (BRR) and runs the Deploy to UAT pipeline? Is IT told first?
65. Rebrand to Compass: do service names, Seq/alert text, email subjects or Confluence/Azure names change?
66. User guides -> ASI SOP: does IT own any of it, and where do the final versions live?
67. Technical hand-off meetings (Price Manager, Tableau): when are they, and is IT expected to attend?

## From Tracy's 11/18 email + the Azure DevOps walk-through (11/19)
Facts: timeline extended ~3 weeks. Approval workflow done 11/20, demo 11/24; SIT 11/23-11/27; Final UAT 11/30-12/18;
Go-live 12/21-12/25; Hypercare 2 weeks, 12/28-1/8/27 (PDF table says "4-weeks" and "1/8/26" - typos). Cost not mentioned.
PDF also lists: prove First of Libraries in P21 Prod; independent contractor for the Current Price comparison report;
IT Project Launch Readiness review; pilot kickoff held (Jim Geerling, Tyler Priewe).
Azure DevOps (read-only look 11/19): Deploy to UAT is run MANUALLY, every run so far; 11/16 run #DeployUAT-20261116.2
(PR 86 "773-new-entity-customer-approval", 40 s) shown as run by Oleksandr Barabanov. ~2-3 UAT deploys a week since 11/2.
Steps: download, stop service, archive current version, clean folder, deploy, patch appsettings, grant service-account
Modify, start service. Mark has Stakeholder access (may not be able to run).

New questions:
68. Who is allowed to run Deploy to UAT today, and who should once ASI owns it? What approval is required first?
69. Written procedure for a UAT deploy, and who tells the UAT testers before it happens? (Deploys hit BRR 2-3 times a week.)
70. Add Environments approvals on UAT and Prod so a run waits for sign-off? Who approves?
71. PR 86 (ALLSURF-773) is already in UAT: does BRR have the view it expects (`asi_view_zilliant_customer`)? Who checks?
72. The approval build is due 11/20 with a 11/24 demo and SIT 11/23-11/27: who deploys it to UAT, and when?
73. "Prove First of Libraries work in P21 Prod": who does this and when, and does it touch Prod data/DynaChanges?
74. The independent contractor for the Current Price comparison report: what P21 / data access do they need, and who grants it?
75. IT Project Launch Readiness review: when, who attends, and what does IT have to show (Prod pipeline, monitoring, support)?
76. Go-live is 12/21-12/25 (Christmas week) with a 2-week hypercare to 1/8: who is on call and who covers the holiday?
77. CONFIRMED 11/19: Mark's Stakeholder access cannot open Repos: `/_git` returns "TF400409: You do not have licensing rights to
    access this feature: Code". Mark needs Basic access (Jossy/Tina or the org admin) to read or clone `p21-zilliant-sync`,
    see Artifacts packages, and likely Environments. Who requests it, and can it be done before the next handoff session?
    Note: the project has two repos - `Zilliant` (empty) and `p21-zilliant-sync` (the code); the picker defaults to the empty one.
78. A green pipeline run only proves the install worked: how do we confirm the sync itself ran OK (Seq, `stg.PriceChangeAudit`)?
79. Azure Artifacts feeds `Releases` and `AllSurfaces` both show "No packages in feed" for Mark (11/19, Stakeholder access).
    Is that an access limit, or are releases not published there at all? The UAT deploy downloads a pipeline artifact
    (`buildPipeline/<run>`), not a Universal Package. Where do release builds actually live, and is the Confluence
    "Releases feed / p21-zilliant-sync" text still accurate?
80. Seq (logs, port 5341) is running on the sync servers and asks for a login (seen 11/30 over Remote Desktop; Hangfire on 5012 not opened yet).
    Does ASI get Seq and Hangfire logins, who administers them, and which environment (Dev, UAT or both) does each show? Dev is
    aszilapi01-dev (100.64.1.15); what is aszilapi01 (100.64.1.16) - Prod?
81. Where will Seq and Hangfire live for Prod, and who watches them after go-live (12/21-12/25)?

## Not yet reviewed
- Confluence: Solution Design Document (.docx attachment - needs download approval), Functional Requirements >
  Integration, Reporting, User Guides, Roadmap, Price Manager, Price IQ; "Unified Customer Assignments Approval Flow";
  "Price Book Assignment - Approval Routing and Process Design"; Jira tickets ALLSURF-773/774/775.
- Email: older status updates (7/1-10/7), "Sprint 9 and Sprint 9QA" thread.
- Possible read-only checks: audit failures 10/19-10/21 in `ZilliantQA`; Dev/BRR/Prod view and DynaChange comparison.
