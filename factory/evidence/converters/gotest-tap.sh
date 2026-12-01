#!/bin/sh
# managed by glass-factory kit v1.7.0 (b1dd4e5), do not edit; change factory/evidence.config.sh or factory/evidence/tests/
# go test -json on stdin -> TAP case lines for the evidence kit ("ok N - pkg Test", "not ok", "# SKIP").
#   UNIT_CMD='go test -json ./... >/tmp/gotest.json 2>&1; rc=$?; factory-gotest-tap </tmp/gotest.json; exit $rc'
# (not a pipe: sh has no pipefail, and go's exit code must reach run-evidence.sh; copied into the test image, see README)
# Every test and subtest is a case; a package that fails without a failing test (build error, panic,
# TestMain) is a failing case of its own. A failing case carries its package as "location" (the report
# says whether this change touched it). Non-JSON lines (compiler output) are passed through as comments;
# a plain-text "FAIL" line (older Go prints build and setup errors as text) adds a failing case.
# Shell + awk on purpose: no JSON parser needed in the project's test image. Self-test: converters/selftest.sh.
awk '
function field(name,   m) {
  if (match($0, "\"" name "\":\"[^\"]*\"")) { m = substr($0, RSTART, RLENGTH); sub("^\"" name "\":\"", "", m); sub("\"$", "", m); return m }
  return ""
}
function failcase(title, pkg) { n++; print "not ok " n " - " title; print "  ---"; print "  location: '\''" pkg "'\''"; print "  ..." }
!/^\{/ { print "# " $0; if ($0 ~ /^FAIL([ \t]|$)/) failcase("go test: " $0, ""); next }
{
  action = field("Action"); pkg = field("Package"); t = field("Test")
  if (action != "pass" && action != "fail" && action != "skip") next
  if (t != "") {
    if (action == "pass") { n++; print "ok " n " - " pkg " " t }
    else if (action == "skip") { n++; print "ok " n " - " pkg " " t " # SKIP" }
    else { failcase(pkg " " t, pkg); failed[pkg] = 1 }
  } else if (action == "fail" && !(pkg in failed)) {
    failcase(pkg " (package failed: build error, panic or TestMain)", pkg)
  }
}
END { print "1.." n + 0 }'
