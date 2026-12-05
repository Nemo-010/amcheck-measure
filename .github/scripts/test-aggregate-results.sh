#!/usr/bin/env bash
# Regression test for aggregate-results.sh: a multi-line requirement record
# must become one line per app. Runs the real aggregator in a scratch repo.
# Usage: test-aggregate-results.sh [path-to-aggregate-results.sh]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
agg=${1:-$here/../aggregate-results.sh}
agg=$(cd "$(dirname "$agg")" && pwd)/$(basename "$agg")
work=$(mktemp -d "${TMPDIR:-/tmp}/agg-test.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: want [$2] got [$3]"; fail=1; fi; }

cd "$work" && git init -q . && git config user.email t@t && git config user.name t
mkdir -p results/job-1/req-app-a results/job-1/req-app-b
echo 0ad > results/tested
# app-a: three sonames, one per line, as requires-run.sh writes them
printf 'libGL.so.1\nlibasound.so.2\nlibnss3.so\n' > results/job-1/req-app-a/requires-raw-app-a
printf 'asound2 nss3\n' > results/job-1/req-app-a/requires-app-a
printf 'opengl=yes vulkan=no\n' > results/job-1/req-app-a/probe-app-a
# app-b: nothing needed
: > results/job-1/req-app-b/requires-raw-app-b
: > results/job-1/req-app-b/requires-app-b
git add -A && git commit -qm base
bash "$agg" >/dev/null 2>&1; echo "aggregator exit $?"

check "raw: one line per app, sonames joined" "app-a libGL.so.1 libasound.so.2 libnss3.so" "$(head -n 1 results/requires-raw)"
check "raw file has exactly one line per app" "2" "$(wc -l < results/requires-raw | tr -d ' ')"
check "requires: one line per app" "2" "$(wc -l < results/requires | tr -d ' ')"
check "probes: one line" "app-a opengl=yes vulkan=no" "$(cat results/probes)"

# static-missing is latest-run-wins: an app flagged in run 1 and clean in run 2 is not listed
cd "$work" || exit 1
mkdir -p results/job-2/req-app-a
: > results/job-2/req-app-a/requires-raw-app-a
: > results/job-2/req-app-a/requires-app-a
printf 'opengl=no vulkan=no\n' > results/job-2/req-app-a/probe-app-a
git add -A && git commit -qm run2
printf 'app-a\n' > results/static-missing   # run 1 flagged app-a (written by the previous run)
git add -A && git commit -qm run1-state
bash "$agg" >/dev/null 2>&1
check "static-missing: app clean in this run is removed" "" "$(grep -x app-a results/static-missing 2>/dev/null)"
mkdir -p results/job-3/req-app-a && printf 'libfoo.so.3\n' > results/job-3/req-app-a/requires-raw-app-a && printf 'foo3\n' > results/job-3/req-app-a/requires-app-a && : > results/job-3/req-app-a/static-missing-app-a
bash "$agg" >/dev/null 2>&1
check "static-missing: flagged again in a later run is listed" "app-a" "$(grep -x app-a results/static-missing 2>/dev/null)"

# results/sized lists every app with a size record, and only those
cd "$work" || exit 1
printf 'app-a dload=1 install=2 appimage=no ai_file=- ai_bytes=- fuse2=no\napp-b dload=0 install=- appimage=no ai_file=- ai_bytes=- fuse2=no\n' > results/sizes
git add -A && git commit -qm sizes-base
bash "$agg" >/dev/null 2>&1
check "sized: one line per app with a size record" "app-a app-b" "$(paste -sd' ' results/sized)"
check "sized: kept across the results reset" "yes" "$(test -f results/sized && echo yes)"
check "sized: no duplicate lines" "2" "$(wc -l < results/sized | tr -d ' ')"

# run-apps: this run's apps only. An app measured in an earlier run stays in
# sizes but must not be in run-apps.
cd "$work" || exit 1
printf 'old-app dload=1 install=2 appimage=no ai_file=- ai_bytes=- fuse2=no\n' >> results/sizes
git add -A && git commit -qm old-app-in-results
mkdir -p results/job-9 && printf 'new-app dload=5 install=6 appimage=no ai_file=- ai_bytes=- fuse2=no\n' > results/job-9/size-new-app
bash "$agg" >/dev/null 2>&1
check "run-apps: only the app measured in this run" "new-app" "$(paste -sd' ' results/run-apps)"
check "run-apps: the older app is still in sizes" "yes" "$(grep -q '^old-app ' results/sizes && echo yes)"
bash "$agg" >/dev/null 2>&1
check "run-apps: empty when nothing was measured" "" "$(cat results/run-apps)"

# evidence: one line per app from its record, latest run wins
cd "$work" || exit 1
mkdir -p results/job-11/req-evapp
printf 'evapp MAIN=shared/bin/evapp NEEDED=libz.so.1 DLOPEN=libGL.so.1 BUNDLED=libz.so.1\n' > results/job-11/req-evapp/evidence-evapp
bash "$agg" >/dev/null 2>&1
check "evidence: the app's line is kept" "evapp MAIN=shared/bin/evapp NEEDED=libz.so.1 DLOPEN=libGL.so.1 BUNDLED=libz.so.1" "$(grep '^evapp ' results/evidence)"
check "evidence: kept across the reset" "yes" "$(test -f results/evidence && echo yes)"

[ "$fail" -eq 0 ] && echo "all aggregate tests passed"
exit "$fail"
