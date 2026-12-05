# flake update remediation reference

reference for the repair jobs in `.github/workflows/update-flake.yml`.

## admission

repair runs after a manually dispatched update on `main` creates a PR and a build job fails. the candidate must differ from the workflow commit only in `flake.lock`. at least one matching diagnostic must record an actionable nix failure. retry warnings, upload-only failures, and missing diagnostics for other targets do not block that failure from reaching the agent. the report lists missing diagnostics and infrastructure failures.

## jobs

| job | result |
| --- | --- |
| `repair-plan` | immutable candidate, input changes, and the matrix of originally failing targets with actionable diagnostics |
| `repair-diagnose`, `repair-diagnose-2`, `repair-diagnose-3` | cumulative draft based on the preceding draft and its focused build failures |
| `repair-focus`, `repair-focus-2`, `repair-focus-3` | builds of the actionable targets on fresh runners |
| `repair-select` | exact draft with a complete, passing set of focused receipts |
| `repair-validate` | builds of all eight workflow targets for the selected draft |
| `repair-publish` | one verified repair commit on the existing PR branch, or a report with no branch change |

an attempt can build a partial repair. a report without edits, a rejected or repeated draft, or the absence of actionable validation evidence ends automatic revision. original inputs are not rebuilt as a baseline. failed-jobs-only reruns do not reuse artifacts from earlier workflow attempts.

## source scope and limits

existing package recipes and local patches under `packages/`, nix files under `overlays/`, and top-level nix files in the workstation `apps` and `gaming` feature directories are eligible. selected sensitive packages and protected settings are excluded by `policy.py`. regular text files retain their modes. a new file must be a text source patch referenced by its changed local `package.nix`. the policy rejects changes to the flake lock, workflows, secrets, and protected configuration.

| limit | value |
| --- | --- |
| repair rounds | three |
| model time | six minutes per round |
| model turns and tokens | 24 turns and 250,000 reported tokens per round |
| source tool calls | 40 per round |
| replacements | 24 per proposal |
| cumulative draft | six files and 300 added or removed lines |
| file and proposal sizes | 64 KiB per file and 128 KiB per proposal |
| focused build time | 120 minutes per target per round |
| final build time | 360 minutes per target |
| build parallelism | two runners per matrix |
| artifact retention | 14 days |

build diagnostics retain bounded logs. when the failed builder has a locally realized source directory in the nix store, the diagnostic may include up to four excerpts from relevant source files or build manifests. these excerpts do not trigger any source fetch or build.

## model access

| setting | value |
| --- | --- |
| runtime | `@earendil-works/pi-coding-agent` at `1.4.0` |
| API | OpenAI Responses at `https://ai-api.colobus-pirate.ts.net/v1` |
| model | `gpt-6.1-sol`, with no fallback |
| credential | `CLIPROXYAPI_REPAIR_KEY` repository secret |
| federation | `TS_REPAIR_CLIENT_ID` and `TS_REPAIR_AUDIENCE` repository variables |
| tailnet identity | ephemeral `tag:ci-repair`, restricted to `svc:ai-api` on TCP 443 |

repository excerpts, upstream excerpts, and build logs can reach the configured upstream model provider through CLIProxyAPI. the model can read and search only its snapshot. build jobs do not receive the model key, a github write token, or cache upload credentials.

## publication and reporting

publication requires successful receipts for all eight targets from the same final draft. the publisher rebuilds the git tree from the checked edits and verifies it matches the tested tree. it checks the PR head and base before updating `automation/update-flake-inputs` with a non-force branch update. `update-flake / repair-validation` records the build result on the repair SHA. the initial failed run and its status remain unchanged.

`repair-report-<workflow-attempt>` contains `report.json`, `report.md`, and a cumulative diff for each admitted attempt. the managed PR description and bot comment summarize the same result. neither a proposed diff nor a focused build pass counts as publication. repair does not upload caches, merge the PR, or deploy a host.
