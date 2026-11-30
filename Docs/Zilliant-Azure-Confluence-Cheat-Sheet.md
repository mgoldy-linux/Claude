# Zilliant: Confluence and Azure DevOps cheat sheet (read-only tour, ~60 min)

Rules: look only. No "Run pipeline", no Edit, don't open secret values, no downloads without approval.
You have Stakeholder access in Azure DevOps; if a screen says "no permission", ask for Basic access.

## Confluence - https://zilliant.atlassian.net/wiki/spaces/ALLSURF
Atlassian emails an 8-digit code when it re-verifies you. Support thread: ticket #00218781.
Read in order:
1. Install & Operations Guide - what the sync service is, where it installs, how it runs
2. Deploying from Azure DevOps - the four pipelines and the UAT promote steps
3. Azure KeyVault - how secrets are meant to be stored
4. AppSettings configuration, Logging, Alerting - settings, Seq, email alerts
5. Assumptions, Issues, Limitations
Tip: press `/` to search ("pipeline", "Seq", "Hangfire").

## Azure DevOps - https://dev.azure.com/AllSurfaces/Zilliant
| Where (left menu) | What it is | What to look at |
|---|---|---|
| Pipelines > All | The 4 pipelines: Build and test, Deploy to DEV, Deploy to UAT, Rollback | Open Deploy to UAT run #DeployUAT-20261110.3 and read the steps top to bottom |
| Pipelines > Environments | Named targets (Dev, UAT) and any approvals | What is registered; is there a Prod? |
| Pipelines > Library | Variable groups UAT-AppSettings, UAT-Secrets | Names only; do not open secret values |
| Repos | The code (p21-zilliant-sync) | README: project structure and data flow |
| Artifacts | Feed "Releases", package p21-zilliant-sync | Version list (what the deploy installs) |

Direct link to pipelines: https://dev.azure.com/AllSurfaces/Zilliant/_build

## Seq and Hangfire (logs and schedules) - on the sync server (corrected 11/30)
Server names (DNS, checked 11/30): `aszilapi01-dev.ahi.local` = 100.64.1.15 (Dev; Dev and UAT share it); `aszilapi01.ahi.local` = 100.64.1.16 (no -dev/-prod in the name; Prod? NOT confirmed - ask). `aszilapi01-dev01` / `-prod01` do not exist. 100.64.1.11 is `webapps` (an earlier note wrongly listed it as the Dev host).
Remote Desktop: Mark signed in to both Dev and 100.64.1.16 on 11/30 (domain AHI, user mgoldyn). Do not retry failed logins (lockout risk).
- Seq (logs): `http://localhost:5341/` inside the server (IE 11 only there; use Edge/Chrome from your PC: `http://aszilapi01-dev.ahi.local:5341/`). It EXISTS but asks for a LOGIN - Jossy asked for access 11/30. Do not guess credentials. Which of the two servers showed the login: not recorded.
- Hangfire dashboard: `:5012/hangfire` - not opened yet. Look only at Recurring Jobs and Failed; never Trigger now / Delete / Requeue.
- Dev and UAT share the Dev host, so check the page for which environment you are looking at.
- `localhost:5341` / `localhost:5012` in screenshots and the README means the machine running the service.

## Vocabulary
- Pipeline: automated checklist that builds/tests/installs the code. Run = one execution. Stage/step = parts of a run.
- Environment: a deploy target (Dev, UAT). Dev and UAT share host ASZILAPI01-DEV; Dev = P21Dev, UAT = P21BusinessRules.
- Library variable group: shared settings/secrets a pipeline reads.
- Artifact: the packaged build that gets deployed.
- Hangfire: scheduler inside the service (input 2:00 AM, output 3:00 AM, sync-check every minute).

## Handoff video (Oleksandr)
17:40-33:50 pipelines and Key Vault; 33:55-47:30 data flow and retries; 0:30-9:00 Seq, alerts, email relay.
