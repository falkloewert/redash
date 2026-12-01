# Evidence kit (Level 1)

One command per project that starts the Level 0 sandbox, runs unit checks and Playwright, records one
step-paced proof video (H.264 MP4 + GIF + step screenshots), writes `EVIDENCE.md` and a deterministic
quality gate (`quality-gate.json`). Exit 0 only if everything passes. CI workflow included.

## Install and update

```bash
# from a glass-factory checkout; <repo> = root of the target git repository
kit/evidence/install.sh <repo> [--dir factory]            # first install
kit/evidence/install.sh <repo> [--dir factory] --update   # kit update, or after changing BASE_BRANCHES / SCOPE_*_RE
```

It refuses to run if the managed paths have uncommitted changes, and prints what it changed.

| Path in the project | Owner | Installer |
|---|---|---|
| `factory/evidence/` (Dockerfile, scripts, `run-evidence.sh`, `lib.sh`, `seed-reset/`, `converters/`, this README, `VERSION`) | kit | overwritten on `--update` (header: managed, do not edit) |
| `.github/workflows/level1-evidence.yml` | kit, rendered from the config | overwritten on `--update` |
| `factory/evidence/tests/*.spec.mjs` | project | never touched |
| `factory/evidence.config.sh` | project | commented template only if missing |
| compose file, mocks, smoke script, `.gitignore` | project | never touched |
| `factory/UNPROVEN.md` (optional) | project | never touched; the report copies it into "Unproven Scope" (docs-based mocks, what the proof does not show) |

The project compose file needs a service `evidence` (profile `evidence`): `build.context: ./factory/evidence`,
`user: "${LOCAL_UID:-1000}:${LOCAL_GID:-1000}"`, `depends_on` app and mock (healthy), the sandbox network,
volume `${ARTIFACTS_DIR:-./factory/artifacts}:/artifacts` plus volumes for routed fixtures. No `environment:`
needed, `run-evidence.sh` passes the config. Also set `name: <PROJECT_PREFIX>-factory`. Add `factory/artifacts/` to `.gitignore`.

Run: `factory/evidence/run-evidence.sh [--keep] [--e2e-only] [--out <dir>]`. While writing specs, start the sandbox once
with `--keep`, then iterate with `--e2e-only`: only Playwright against the running sandbox (resets still run before
every test), no unit or smoke checks, no quality gate. Its report always says FAIL and its `quality-gate.json` is
never ok, so only a full run gives a verdict; it exits 3 when Playwright passed, never 0. It rebuilds the evidence
image (your specs), not the app: after an app change run `--keep` again. Stop the kept sandbox with the command `--keep` prints. If the sandbox does not start (build error, busy
port, unhealthy service), the run still writes a FAIL `EVIDENCE.md` with the end of `sandbox-start.log` and tears down (with `--keep` the
containers stay for inspection). Artifacts go to `factory/artifacts/` (wiped each
run, only with the `.evidence-artifacts` marker; an inherited `ARTIFACTS_DIR` is ignored). A `COMPOSE_PROJECT_NAME`
from the environment must start with `<PROJECT_PREFIX>-evidence-` or `-factory`, so a real install is never hit.

## Specs

Specs live in `factory/evidence/tests/`: `*regression.spec.mjs` (fast, video only on failure) and exactly one
`proof-flow.spec.mjs` (the proof video). Every spec imports `test`, `expect`, `APP_URL`, `MOCK_URL`,
`INSPECTOR_URL` from `../scripts/sandbox.mjs` and the step helpers from `../scripts/proof-helpers.mjs`.
The auto fixture resets the project state before each test, routes fixtures, and fails the test if a request
leaves the sandbox. The quality gate (`specs_use_sandbox_fixture`) fails if any spec imports `@playwright/test` (or `playwright`) directly.
A test that opens another browser context (a second window or device) fences it with `fenceContext(context)`
from the same module and checks the returned list; the proof video records one page, so a second tab's part of
a proof runs through the app's API.
The step banner stays on screen when the page navigates inside a step (login redirect, `page.goto`, reload);
`finishStep` records whether it was visible (`bannerVisible` in `proof-steps.json`), and the gate
(`step_banner_visible`) fails a step without it. A page that replaces its whole `<body>` calls `session.refreshBanner()`.
Video length (gate `proof_video_length`, same numbers as the skill): 3–45 s in total, each step at most 15 s, at
most 5 s outside any step (page loads, waits between `finishStep` and the next `beginStep`, before step 1 after
`markReady()`; the video before `createProofSession` counts too). The report splits the length into "in steps" and "outside steps".
Step screenshots (`finishStep`) show the viewport, the frame the video shows; the gate fails a screenshot of
another size than the video. A step that needs the whole scrolled page passes `finishStep({ ..., fullPage: true })`
(same width, taller is fine).
Unit test runners of the project collect `*.spec.mjs` by default: exclude the factory folder from them (vitest
`test.exclude`, jest `testPathIgnorePatterns`, CI scripts that list test files); `install.sh` points out the configs it finds. Quality gate and report formats: see the skill `level1-evidence`.

## Unit tests

`UNIT_CMD` prints TAP case lines (`ok N - name`, `not ok N - name`, `# SKIP`). Where it runs:
- `UNIT_RUNNER=service`, own test service (the usual case): any project whose tests need installed
  dependencies. Production images drop dev dependencies, so do not run the tests in the app service. Add a
  service `unit` built from `factory/unit/Dockerfile` (installs all dependencies including dev ones,
  `command: sleep infinity`), on the sandbox network, and `UNIT_SERVICE=unit`. Tests that use the database
  wait for the migrated database: the app usually migrates on start, so `depends_on: { web: { condition: service_healthy } }`.
- `UNIT_RUNNER=node`: a throwaway `node` container without network, repository read-only. Only for tests
  without installed dependencies (`node --test` on plain modules); with `node_modules` to install it cannot work.
- `UNIT_RUNNER=service` with the app service (`UNIT_SERVICE=web`): only if the app image has the test runner (the demo).

Runners without TAP output: `converters/gotest-tap.sh` turns `go test -json` into TAP (every test and
subtest a case, a package that fails without a failing test, e.g. a build error, a red case of its own).
Copy it into the unit image (`COPY factory/evidence/converters/gotest-tap.sh /usr/local/bin/factory-gotest-tap`)
and set `UNIT_CMD='go test -json ./... >/tmp/gotest.json 2>&1; rc=$?; factory-gotest-tap </tmp/gotest.json; exit $rc'` (no pipe: `sh` has no pipefail, and the exit code of `go test` must reach the runner). `converters/selftest.sh` checks it
against recorded output.

Red unit cases: the report names their test file (the runner's `location:`, the package for Go, or a path in
the case name) and says whether this change touches it (the file, its package, a source file of the same
name). "Not touched by this change, possibly flaky (re-run)" is a hint for the human (it does not follow
imports); without a change set or for an unmatched package it says "cannot tell". The verdict stays FAIL.

## Database reset (`seed-reset`, PostgreSQL)

Every test starts from the seed (`RESET_REQUESTS`). An app with a database but without a test reset
endpoint gets the kit's seed-reset service instead of a change to its code:

```yaml
  seed-reset:
    build: ./factory/evidence/seed-reset
    environment:
      DATABASE_URL: postgresql://app:local_dev_only@db:5432/app_factory
    volumes:
      - ./factory/seed.sql:/seed/seed.sql:ro
    depends_on:
      web: { condition: service_healthy }   # the app ran its migrations
    healthcheck:
      test: ["CMD", "wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8090/health"]
    networks: [sandbox]
```

`RESET_REQUESTS="POST http://seed-reset:8090/reset; POST $MOCK_URL/_mock/reset"`. `POST /reset` runs
`seed.sql` in one transaction. It refuses, on every request:
- a `DATABASE_URL` that is not plain `postgresql://user[:password]@service[:port]/<name>_factory` (one `@`,
  a lowercase service name without dots, not `localhost`, no query string, no percent-encoding, no second host),
- a host that does not resolve to an address on the service's own networks (the sandbox),
- a seed that starts with a psql backslash command. The seed goes to the server as SQL (`psql -c`), so
  `\connect` and other meta-commands never run; psql gets no URL, no inherited `PG*` environment and no `.psqlrc`.

`seed.sql` is project-owned and plain SQL (up to about 120 KB, the size of one command argument): start with
a check of `current_database()` as a second fence, remove the user data, insert the seed rows. Do not empty
every table: migrations often insert reference rows (a default tenant, roles, settings) and the app may keep
keys or caches in the database; truncate the user-data roots (`users`, sessions, flows, logs) with `CASCADE`
instead. State outside the database (in-memory rate limiters, caches) is not reset: give every test its own
seed user, or restart the service. MySQL and other databases are not supported yet.

Logins: a reset usually ends every session (users are re-created). Log in inside each test through a
small project helper next to the specs (`tests/helpers.mjs`). The proof calls `createProofSession`, then logs in, then
`markReady()` (the login is trimmed from the video) unless the login is part of the ticket; regression specs fill the form directly.

## Config reference (`factory/evidence.config.sh`)

Plain `KEY=value`, sourced by bash. Required: `PROJECT_PREFIX`, `APP_URL`, `MOCK_URL`.

| Key | Default | Meaning |
|---|---|---|
| `PROJECT_PREFIX` | required | Prefix of compose project names (`<prefix>-evidence-<pid>-<rand>`) and of accepted inherited names |
| `COMPOSE_FILE` | `docker-compose.factory.yml` | Sandbox compose file, relative to the repo root |
| `BASE_BRANCHES` | `main` | Branches PRs go into (space-separated, e.g. `main dev`): the workflow runs for PRs into them (rendered by `install.sh`); the first is the local diff base (`BASE_REF` overrides it) |
| `APP_URL`, `MOCK_URL` | required | As the browser inside the sandbox network sees them (`http://web:8080`); service and port are also used to find the host ports |
| `INSPECTOR_URL` | `MOCK_URL` | Page of the mock listing what the app sent |
| `APP_PORT_VAR`, `MOCK_PORT_VAR` | empty | Compose variables for the host ports of app and mock (found again for `--keep` and `SMOKE_CMD`). The runner sets every host-port variable of the compose file to `0` (ephemeral) unless already set: `- "127.0.0.1:${VAR:-1234}:80"` and `published: ${VAR:-1234}` in list form. A fixed host port gets a warning (parallel runs collide) |
| `SANDBOX_ENV` | empty | `KEY=value` pairs exported to the sandbox unless already set (e.g. mock tick) |
| `RESET_REQUESTS` | empty | `METHOD URL; METHOD URL`, sent before every test |
| `ROUTED_FIXTURES` | empty | `<url glob> => <file in the evidence container>; ...` for hosts outside the sandbox |
| `ALLOWED_ORIGINS` | empty | Extra origins the browser may reach (`;`-separated); everything else is blocked and fails the test |
| `UNIT_RUNNER` | `node` | `node` (throwaway container, repo read-only, no network; only for tests without installed dependencies), `service` (`compose exec`, see "Unit tests"), `none` |
| `UNIT_SERVICE`, `UNIT_NODE_IMAGE`, `UNIT_CMD` | | Service for `service`; image for `node` (default: first `node:` image of the compose file); `sh` snippet printing TAP lines |
| `UNIT_LABEL` | `Unit Tests` | Wording in the report |
| `KNOWN_SKIPS` | empty | Unit cases the project skips on purpose, exact names as `UNIT_CMD` prints them (without `# SKIP`), one per line. They are listed in the report as known skips; any other skip still fails the gate. An entry that no longer shows up is reported in the run log |
| `SMOKE_CMD` | empty | Host command from the repo root, counts as one TAP case; ports in `EVIDENCE_APP_PORT`, `EVIDENCE_MOCK_PORT` and the `*_PORT_VAR` names |
| `ENVIRONMENT_DESC` | empty | Report line "Isolated ... Sandbox (`<this>`, 0 prod secrets)" |
| `SCOPE_VERIFICATION_RE`, `SCOPE_SENSITIVE_RE`, `SCOPE_SENSITIVE_LABEL` | generic | Which changed files must be disclosed in the report; rendered into the workflow by `install.sh` |
| `PW_TIMEOUT_MS`, `PW_PROOF_TIMEOUT_MS` | `45000`, same | Playwright test timeouts |
| `NOTIFY` | `none` | `nextcloud-talk`: push the result and proof video to a Talk room (CI only, see below) |
| `NOTIFY_NC_URL`, `NOTIFY_NC_USER`, `NOTIFY_NC_TALK_ROOM` | | Nextcloud base URL, bot account, room token; rendered into the workflow |
| `NOTIFY_RETENTION_DAYS` | `30` | Uploaded videos older than this are deleted on the next run |

## CI

The workflow runs the sandbox read-only, uploads the bundle and a second job (never checking out PR code)
publishes GIF, MP4 and screenshots to the `factory-evidence-previews` branch and comments on the PR. GIF first.
Public repository: the MP4 link goes through jsDelivr pinned to the commit SHA (plays on phones).
Private repository or MP4 over 20 MB: raw GitHub download, labelled "Download MP4 (phones: use the GIF above)".

## Notify the reviewer (`NOTIFY=nextcloud-talk`)

After the PR comment, the publish job uploads `proof.mp4` into the bot account's files (`Evidence/`) and
shares it into the Talk room with result, test counts and PR link as caption. Talk plays the video in the
app and pushes a notification, also for private repositories. Without a video (sandbox failed early) it
posts the caption as a text message. The step never fails the job.

Setup (once per Nextcloud):
1. A dedicated account for the bot (no admin, no groups, small quota), not a personal or multi-purpose one:
   its app password sits in CI secrets. `occ user:add --password-from-env factory-bot`,
   `occ user:auth-tokens:add factory-bot --name=agent-factory-notify-<date>` (Nextcloud app passwords do not
   expire: rotate them by hand).
2. The bot creates a group conversation and adds the reviewers (Talk API or UI); its token is the last part of the room URL.
3. Config `NOTIFY*`, `install.sh --update`, and the repository secret `NEXTCLOUD_NOTIFY_APP_PASSWORD`
   (`gh secret set NEXTCLOUD_NOTIFY_APP_PASSWORD -R <owner>/<repo>`; needs repo admin). The Nextcloud must
   be reachable from the CI runners.

Platform notes for customers: the video shows the application under test. With Nextcloud Talk it stays on
the customer's own server; with hosted messengers (Telegram, Slack, Teams) it lives on the provider's
servers. Only Nextcloud Talk is implemented and tested so far.
