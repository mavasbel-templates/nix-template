# shellcheck shell=bash disable=SC2034 # FIX is read by the tier scripts that source this one
# Shared assertions for the four test tiers. Every test name starts with its
# scenario ID and tier word, e.g. "UC-NIX-SECRETS-01 unit mask long value".
# Every t_run also asserts that neither stdout nor stderr holds the fake value.

ROOT="$(cd "${BASH_SOURCE[0]%/*}/.." && pwd)"
FIX="$ROOT/tests/fixtures"
FAKE="example-token-not-real"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
passed=0
failed=0

t_pass() {
	echo "ok $1"
	passed=$((passed + 1))
}

t_fail() {
	echo "FAIL $1: $2" >&2
	failed=$((failed + 1))
}

t_eq() {
	# usage: t_eq <name> <want> <got>
	if [ "$2" = "$3" ]; then
		t_pass "$1"
	else
		t_fail "$1" "want=[$2] got=[$3]"
	fi
}

t_run() {
	# usage: t_run <name> <exit> <stdout> <stderr part> -- <command...>
	# Runs the command in the current shell, so outvars it sets stay visible.
	local name="$1" want_exit="$2" want_out="$3" want_err="$4" got_exit=0 out err
	shift 5
	"$@" >"$WORK/out" 2>"$WORK/err" || got_exit=$?
	out="$(cat "$WORK/out")"
	err="$(cat "$WORK/err")"
	case "$out$err" in
	*"$FAKE"*)
		t_fail "$name" "fake value leaked: stdout=[$out] stderr=[$err]"
		return
		;;
	esac
	case "$err" in
	*"$want_err"*)
		if [ "$got_exit" = "$want_exit" ] && [ "$out" = "$want_out" ]; then
			t_pass "$name"
			return
		fi
		;;
	esac
	t_fail "$name" "exit=$got_exit stdout=[$out] stderr=[$err]"
}

t_done() {
	# usage: t_done <tier>
	echo "$1 tests: $passed passed, $failed failed"
	[ "$failed" -eq 0 ]
}
