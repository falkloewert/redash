#!/bin/sh
# managed by glass-factory kit v1.7.0 (b1dd4e5), do not edit; change factory/evidence.config.sh or factory/evidence/tests/
# Self-test of the TAP converters against recorded runner output (fixtures/).
# go-test.json: real "go test -json ./... 2>&1" of a module with a passing, failing, skipped and table test,
# a package that does not compile and a package without tests (Go 1.24).
set -eu
DIR="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
"$DIR/gotest-tap.sh" < "$DIR/fixtures/go-test.json" > "$TMP"
if ! diff -u "$DIR/fixtures/go-test.tap" "$TMP"; then
  echo "[converters] FAIL: gotest-tap.sh output differs from fixtures/go-test.tap" >&2
  exit 1
fi
# Compiler output of older Go versions is plain text: kept as a TAP comment, never read as a case.
[ "$(printf 'ok  \texample.com/x\nbroken.go:1: undefined\n' | "$DIR/gotest-tap.sh")" = "$(printf '# ok  \texample.com/x\n# broken.go:1: undefined\n1..0')" ] \
  || { echo "[converters] FAIL: gotest-tap.sh must turn non-JSON lines into comments" >&2; exit 1; }
# ... but a plain-text FAIL line of such a version is a failing case, never a green run.
printf 'FAIL\texample.com/x [setup failed]\n' | "$DIR/gotest-tap.sh" | grep -q '^not ok 1 - go test: FAIL' \
  || { echo "[converters] FAIL: gotest-tap.sh must turn a plain-text FAIL line into a failing case" >&2; exit 1; }
echo "[converters] PASS: gotest-tap.sh (pass, fail, skip, subtests, build error, package without tests, plain text, plain-text FAIL)"
