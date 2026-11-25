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

## Seq and Hangfire (logs and schedules) - host ASZILAPI01-DEV (100.64.1.11)
Found 11/25: this host accepts connections from Mark's PC on both ports (TCP test only; pages not opened by Claude).
- Seq (logs): http://aszilapi01-dev.ahi.local:5341/ - needs a login (ask Oleksandr/Jossy). Probable, not confirmed.
- Hangfire dashboard: http://aszilapi01-dev.ahi.local:5012/hangfire - look only at Recurring Jobs and Failed; never Trigger now / Delete / Requeue.
- Dev and UAT share this host, so check the page for which environment you are looking at.
- `localhost:5341` / `localhost:5012` in screenshots and the README means the machine running the service (here, probably this host).

## Vocabulary
- Pipeline: automated checklist that builds/tests/installs the code. Run = one execution. Stage/step = parts of a run.
- Environment: a deploy target (Dev, UAT). Dev and UAT share host ASZILAPI01-DEV; Dev = P21Dev, UAT = P21BusinessRules.
- Library variable group: shared settings/secrets a pipeline reads.
- Artifact: the packaged build that gets deployed.
- Hangfire: scheduler inside the service (input 2:00 AM, output 3:00 AM, sync-check every minute).

## Handoff video (Oleksandr)
17:40-33:50 pipelines and Key Vault; 33:55-47:30 data flow and retries; 0:30-9:00 Seq, alerts, email relay.
