#!/usr/bin/env bash
# Tests for install-budget.sh: one budget shared by all install attempts of an app.
# Exit 0 only when every case matches.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
budget=${BUDGET_FILE:-$here/install-budget.sh}
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: want [$2] got [$3]"; fail=1; fi; }

. "$budget"
install_deadline_set 3
left=$(install_left)
check "fresh budget: time left is positive" "yes" "$([ "$left" -gt 0 ] && [ "$left" -le 3 ] && echo yes || echo no)"
sleep 4
left=$(install_left)
check "budget spent after the time passes: zero or less" "yes" "$([ "$left" -le 0 ] && echo yes || echo no)"
install_left >/dev/null
second=$(install_left)
check "the budget does not restart when read again" "yes" "$([ "$second" -le 0 ] && echo yes || echo no)"

[ "$fail" -eq 0 ] && echo "all install-budget tests passed"
exit "$fail"
