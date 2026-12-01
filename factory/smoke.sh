#!/usr/bin/env bash
# Smoke check of the factory sandbox from the host: seed reset, login page, the seeded query run through
# Redis and an RQ worker against the warehouse database, and the seeded alert's Slack message in the mock
# (web, worker, Redis, both databases and the Slack mock in one go).
set -euo pipefail

WEB="http://127.0.0.1:${FACTORY_WEB_PORT:-18500}"
SLACK="http://127.0.0.1:${FACTORY_SLACK_PORT:-18501}"
KEY="localdevonlyadminapikey00000000000000000"   # seed admin's API key (factory/seed.sql), dummy
die() { echo "smoke: $*" >&2; exit 1; }
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1]))" "$1"; }
api() { curl -sSf -H "Authorization: Key $KEY" -H 'content-type: application/json' "$@"; }

# seed-reset has no host port: reset from inside the sandbox (COMPOSE_PROJECT_NAME of the run).
docker compose -f docker-compose.factory.yml exec -T seed-reset \
  wget -q -O /dev/null --post-data= http://127.0.0.1:8090/reset || die "seed reset failed"
curl -sSf -X DELETE "$SLACK/_mock/events" >/dev/null || die "could not clear the Slack mock"

curl -sSf "$WEB/login" | grep -q '<form' || die "login page has no form"

job="$(api -X POST -d '{"max_age": 0}' "$WEB/api/queries/1/results" | json 'd["job"]["id"]')" || die "could not start query 1"
for _ in $(seq 1 60); do
  status="$(api "$WEB/api/jobs/$job" | json 'd["job"]["status"]')"
  [ "$status" = 3 ] && break
  [ "$status" = 4 ] && die "query 1 failed: $(api "$WEB/api/jobs/$job")"
  sleep 0.5
done
[ "$status" = 3 ] || die "query 1 did not finish (job status $status): is the worker running?"
rows="$(api "$WEB/api/queries/1/results" | json 'len(d["query_result"]["data"]["rows"])')"
[ "$rows" -ge 1 ] || die "query 1 returned no rows"

for _ in $(seq 1 40); do
  count="$(curl -sSf "$SLACK/_mock/events" | json 'len(d)')"
  [ "$count" -ge 1 ] && break
  sleep 0.5
done
[ "${count:-0}" -ge 1 ] || die "no Slack message for alert 1 (worker alert check)"

echo "smoke: ok (login page, query 1 through the worker: $rows row(s), alert 1 sent $count Slack message(s))"
