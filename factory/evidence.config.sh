#!/usr/bin/env bash
# Evidence kit config of the Redash sandbox (kit reference: factory/evidence/README.md).

PROJECT_PREFIX=redash
COMPOSE_FILE=docker-compose.factory.yml
BASE_BRANCHES=master
APP_URL=http://web:5000
# The "third party" here: the Slack incoming-webhook mock. Its page shows messages as Slack would.
MOCK_URL=http://slack-mock:8080
APP_PORT_VAR=FACTORY_WEB_PORT
MOCK_PORT_VAR=FACTORY_SLACK_PORT
# The runner makes only the two ports above ephemeral; Mailpit's host port too, or parallel runs collide.
SANDBOX_ENV="FACTORY_MAIL_PORT=0"

# The browser loads the user's avatar from Gravatar: a local image instead (factory/fixtures).
ROUTED_FIXTURES="https://www.gravatar.com/** => /fixtures/avatar.png"

# Redash database back to factory/seed.sql (kit seed-reset), Slack mock and Mailpit empty.
RESET_REQUESTS="POST http://seed-reset:8090/reset; DELETE $MOCK_URL/_mock/events; DELETE http://mailpit:8025/api/v1/messages"

# pytest in the "unit" service (upstream CI's image and dependency groups, own testdb/testredis).
# JUnit XML converted to TAP case lines by factory/unit/junit-tap.py (mounted at /factory-unit).
UNIT_RUNNER=service
UNIT_SERVICE=unit
UNIT_LABEL="pytest (tests/)"
UNIT_CMD='pytest -p no:cacheprovider -q --junitxml=/tmp/junit.xml tests/ >/tmp/pytest.log 2>&1; tail -n 5 /tmp/pytest.log | sed "s/^/# /"; python3 /factory-unit/junit-tap.py /tmp/junit.xml'
# Upstream skips this one on purpose (@skip: "sqlalchemy-searchable > 1.0 doesn't support searching for emails").
KNOWN_SKIPS="
tests.models.test_queries.QueryTest::test_search_query_parser_emails
"
SMOKE_CMD="factory/smoke.sh"

ENVIRONMENT_DESC='Redash `web` + RQ `worker` + `scheduler` + Redis + PostgreSQL `db` (Redash and warehouse) + Slack mock `slack-mock` + Mailpit, no internet'

SCOPE_VERIFICATION_RE='(^|[\/._-])(tests?|__tests__|specs?|mocks?|e2e|evidence|fixtures?)([\/._-]|$)|docker-compose|run-evidence\.sh|smoke\.sh'
SCOPE_SENSITIVE_RE='(^|[\/._-])(auth|authentication|security|migrations?|permissions?|crypto|session|destinations|settings)([\/._-]|$)|(^|\/)Dockerfile|(^|\/)(docker-)?compose[^\/]*\.ya?ml$|\.github\/|^factory\/|\.env|secret|evidence\.config\.sh'
SCOPE_SENSITIVE_LABEL="Sensitive paths (auth, permissions, alert destinations, settings, migrations, Docker, CI, factory sandbox, secrets)"

PW_TIMEOUT_MS=60000
PW_PROOF_TIMEOUT_MS=90000
