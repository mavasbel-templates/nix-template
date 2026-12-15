#!/usr/bin/env bash
# Component tier: the inbound CLI use case (bin/secrets) and the composition
# root with a fake SecretsPort adapter. No secrets file, no jq.
# usage: bash tests/component/cli_test.sh
# shellcheck disable=SC2034 # the fake sets the SecretsPort error globals read by bin/secrets
set -u
# shellcheck source=../helpers.sh
. "${BASH_SOURCE[0]%/*}/../helpers.sh"
# shellcheck source=../../bin/secrets
. "$ROOT/bin/secrets"

fake_get() {
	# Fake SecretsPort: FAKE_RESULT=ok returns the fake value, denied audits,
	# anything else is an error code with FAKE_EXIT and FAKE_DETAIL.
	case "$FAKE_RESULT" in
	ok)
		printf -v "$1" '%s' "$FAKE"
		;;
	denied)
		printf 'audit event=secret-denied path=%s\n' "${2%%#*}" >&2
		SECRETS_ERROR=denied
		return 4
		;;
	*)
		SECRETS_ERROR="$FAKE_RESULT"
		SECRETS_ERROR_DETAIL="$FAKE_DETAIL"
		return "$FAKE_EXIT"
		;;
	esac
}
SECRETS_IMPL=fake
FAKE_DETAIL=""
FAKE_EXIT=0

P="UC-NIX-SECRETS-01 component"
N="UC-NIX-SECRETS-N1 component"

FAKE_RESULT=ok
t_run "$P check prints the masked value" 0 "API_TOKEN=exam****" "" -- cli_check API_TOKEN
t_run "$P check masks a vault name" 0 "secret/app#api_token=exam****" "" -- cli_check "secret/app#api_token"

wire() {
	composition_wire || return
	printf '%s' "$SECRETS_IMPL"
}
unset SECRETS_BACKEND SECRETS_FILE SECRETS_ALLOWED_PATHS
SECRETS_FILE=e.env t_run "$P wire defaults to envfile" 0 "secrets_envfile" "" -- wire
t_eq "$P wire envfile parameter" "e.env" "$SECRETS_ENVFILE_PATH"
SECRETS_FILE=v.json SECRETS_BACKEND=vault-shape SECRETS_ALLOWED_PATHS=a,b \
	t_run "$P wire vault-shape" 0 "secrets_vault_shape" "" -- wire
t_eq "$P wire vault-shape parameters" "v.json|a,b" "$SECRETS_VAULT_PATH|$SECRETS_VAULT_ALLOWED"
SECRETS_IMPL=fake

FAKE_RESULT=denied
t_run "$N denied path exits 4 with one audit line" 4 "" "audit event=secret-denied path=secret/other" -- \
	cli_check "secret/other#api_token"
t_eq "$N denied path prints no secrets message" "audit event=secret-denied path=secret/other" "$(cat "$WORK/err")"

error_case() {
	# usage: error_case <label> <error> <detail> <exit> <message>
	FAKE_RESULT="$2"
	FAKE_DETAIL="$3"
	FAKE_EXIT="$4"
	t_run "$N $1" "$4" "" "secrets: $5" -- cli_check NAME
}
error_case "invalid name" invalid_name "" 2 "invalid secret name"
error_case "invalid vault name hint" invalid_name "expected <path>#<key>" 2 "invalid secret name, expected <path>#<key>"
error_case "malformed line carries the number" malformed_line 3 2 "malformed line 3"
error_case "missing file" file_missing f.env 3 "secrets file not found: f.env"
error_case "malformed file" malformed_file v.json 2 "malformed secrets file: v.json"
error_case "missing path" path_missing secret/x 3 "secret path not found: secret/x"
error_case "missing key" missing NAME 3 "secret not found: NAME"
error_case "non-string value" not_string NAME 2 "secret is not a string: NAME"
error_case "missing jq" jq_missing jq 3 "jq not found"
error_case "unknown adapter error" other "" 2 "secret error: other"

t_run "$N usage without name" 2 "" "usage: secrets secret check NAME" -- cli_main secret check
t_run "$N usage wrong verb" 2 "" "usage: secrets secret check NAME" -- cli_main secret show NAME
t_run "$N usage wrong command" 2 "" "usage: secrets secret check NAME" -- cli_main config check NAME
t_run "$N SECRETS_FILE unset" 2 "" "secrets: SECRETS_FILE is not set" -- cli_main secret check NAME
SECRETS_FILE=x SECRETS_BACKEND=other \
	t_run "$N unknown backend" 2 "" "secrets: unknown SECRETS_BACKEND" -- cli_main secret check NAME

t_done component
