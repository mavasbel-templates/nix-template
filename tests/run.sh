#!/usr/bin/env bash
# Runs the four test tiers in order with the bash that runs this script.
# usage: bash tests/run.sh [APP]   (APP: e2e command under test, default bin/secrets)
set -u
DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
fail=0
"$BASH" "$DIR/unit/core_test.sh" || fail=1
"$BASH" "$DIR/component/cli_test.sh" || fail=1
"$BASH" "$DIR/live/adapters_test.sh" || fail=1
"$BASH" "$DIR/e2e/secrets_test.sh" "$@" || fail=1
exit "$fail"
