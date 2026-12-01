# AGENTS.md

## Factory sandbox (glass-factory Level 0 + Level 1)

Local, offline sandbox for agents and CI: `docker-compose.factory.yml` (project name `redash-factory`, never the folder name). Every credential in it is a dummy.

| Service | What | Host port (loopback) |
| --- | --- | --- |
| `db` | PostgreSQL 18: Redash's database `redash_factory` and the `warehouse` database it queries (`factory/db-init/warehouse.sql`, read-only login `analyst`) | none |
| `redis` | Redis 7: RQ queues and Redash's cache | none |
| `migrate` | One-shot: `create_tables` on a fresh database, `db upgrade` on an existing one | none |
| `web` | Redash server (gunicorn) built from this checkout, with the frontend | `FACTORY_WEB_PORT` (18500) |
| `worker` | RQ workers (supervisord, all queues): queries, alert checks, notifications | none |
| `scheduler` | RQ scheduler: periodic jobs | none |
| `slack-mock` | Slack incoming-webhook mock (`factory/mocks/slack`): page at `/`, `/_mock/events`, `DELETE /_mock/events` | `FACTORY_SLACK_PORT` (18501) |
| `mailpit` | SMTP server and mail inspector (`/api/v1`, `DELETE /api/v1/messages`) | `FACTORY_MAIL_PORT` (18502) |
| `seed-reset` | Kit service: `POST /reset` runs `factory/seed.sql` | none |
| `testdb`, `testredis`, `unit` | pytest with upstream CI's image and dependency groups (`main,all_ds,dev`); the suite drops all tables and flushes Redis, so it never touches `db` or `redis` | none |

The browser in the sandbox uses `http://web:5000` and `http://slack-mock:8080`. Not in the sandbox: real Slack, mail, OAuth/SAML/LDAP, the data sources other than PostgreSQL, version checks (`REDASH_VERSION_CHECK=false`), Gravatar (the browser gets a local image, see `factory/evidence.config.sh`), the internet.

- Start: `docker compose -f docker-compose.factory.yml up -d --build --wait`
- Seed and smoke: `factory/smoke.sh` (seed reset, runs the seeded query through the worker, checks the alert's Slack message)
- pytest: `docker compose -f docker-compose.factory.yml exec -T unit pytest tests/`
- Evidence run (pytest, smoke, Playwright proof video, quality gate): `factory/evidence/run-evidence.sh`
- Teardown: `docker compose -f docker-compose.factory.yml down -v`

Seed (`factory/seed.sql`, before every browser test): organization `Factory`, admin `admin@factory.local` / `local-dev-only` (API key `localdevonlyadminapikey00000000000000000`), data source `Warehouse` (PostgreSQL `warehouse` as `analyst`), query 1 `Blocked queries` (`SELECT * FROM blocked_queries`), Slack destination `Slack #alerts` (`http://slack-mock:8080/services/T000/B000/local-dev-only`), alert 1 `Queries blocked over 10 s` (`seconds_blocked > 10`, custom subject and body, state `unknown`) subscribed to it. Running query 1 triggers the alert: the worker sends one Slack message.

Slack mock failure triggers (last segment of the webhook path): `fail-404` answers 404 `no_service`, `archived` 410 `channel_is_archived`, `slow` answers after 7 s (Redash's timeout is 5 s); invalid JSON 400 `invalid_payload`. Contract and source: `factory/mocks/slack/contract.md`.

`.dockerignore` excludes `/factory/`, so evidence artifacts never reach the Redash image; the pytest service mounts `factory/unit` read-only.
