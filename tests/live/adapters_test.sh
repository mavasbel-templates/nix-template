#!/usr/bin/env bash
# Live tier: the real SecretsPort adapters (envfile, vault-shape with jq) on the
# fixture files in tests/fixtures. Needs jq on PATH.
# usage: bash tests/live/adapters_test.sh
# shellcheck disable=SC2034 # adapter construction parameters are read by the sourced adapters
set -u
# shellcheck source=../helpers.sh
. "${BASH_SOURCE[0]%/*}/../helpers.sh"
# shellcheck source=../../lib/composition.sh
. "$ROOT/lib/composition.sh"

P="UC-NIX-SECRETS-01 live"
N="UC-NIX-SECRETS-N1 live"

envfile() {
	# usage: envfile <file> <name>; prints the masked value
	local value masked
	SECRETS_ENVFILE_PATH="$1"
	secrets_envfile_get value "$2" || return
	core_mask masked "$value"
	printf '%s' "$masked"
}

vault() {
	# usage: vault <file> <name>; prints the masked value
	local value masked
	SECRETS_VAULT_PATH="$1"
	SECRETS_VAULT_ALLOWED="secret/app,secret/missing"
	secrets_vault_shape_get value "$2" || return
	core_mask masked "$value"
	printf '%s' "$masked"
}

SECRETS_ENVFILE_PATH="$FIX/secrets.env"
secrets_envfile_get value API_TOKEN
t_eq "$P envfile returns the full value" "$FAKE" "$value"
t_run "$P envfile plain value" 0 "exam****" "" -- envfile "$FIX/secrets.env" API_TOKEN
t_run "$P envfile export prefix" 0 "exam****" "" -- envfile "$FIX/secrets.env" EXPORTED_TOKEN
t_run "$P envfile double quotes" 0 "exam****" "" -- envfile "$FIX/secrets.env" DOUBLE_QUOTED
t_run "$P envfile single quotes" 0 "exam****" "" -- envfile "$FIX/secrets.env" SINGLE_QUOTED
t_run "$P envfile no interpolation" 0 "\$HOM****" "" -- envfile "$FIX/secrets.env" LITERAL
t_run "$P envfile short value" 0 "****" "" -- envfile "$FIX/secrets.env" SHORT
SECRETS_VAULT_PATH="$FIX/vault.json"
SECRETS_VAULT_ALLOWED="secret/app"
secrets_vault_shape_get value "secret/app#api_token"
t_eq "$P vault-shape returns the full value" "$FAKE" "$value"
t_run "$P vault-shape allowed path" 0 "exam****" "" -- vault "$FIX/vault.json" "secret/app#api_token"

errors() {
	# usage: errors <command...>; prints SECRETS_ERROR|SECRETS_ERROR_DETAIL
	local code=0
	"$@" || code=$?
	printf '%s|%s' "$SECRETS_ERROR" "$SECRETS_ERROR_DETAIL"
	return "$code"
}
t_run "$N envfile invalid name" 2 "invalid_name|" "" -- errors envfile "$FIX/secrets.env" BAD-NAME
t_run "$N envfile empty name" 2 "invalid_name|" "" -- errors envfile "$FIX/secrets.env" ""
t_run "$N envfile malformed line" 2 "malformed_line|3" "" -- errors envfile "$FIX/malformed.env" API_TOKEN
t_run "$N envfile unclosed quote" 2 "malformed_line|1" "" -- errors envfile "$FIX/unclosed.env" API_TOKEN
t_run "$N envfile missing file" 3 "file_missing|$FIX/absent.env" "" -- errors envfile "$FIX/absent.env" API_TOKEN
t_run "$N envfile missing key" 3 "missing|MISSING" "" -- errors envfile "$FIX/secrets.env" MISSING
t_run "$N vault-shape name without key" 2 "invalid_name|expected <path>#<key>" "" -- \
	errors vault "$FIX/vault.json" "secret/app"
t_run "$N vault-shape denied path is audited" 4 "denied|secret/other" "audit event=secret-denied path=secret/other" -- \
	errors vault "$FIX/vault.json" "secret/other#api_token"
t_run "$N vault-shape missing file" 3 "file_missing|$FIX/absent.json" "" -- \
	errors vault "$FIX/absent.json" "secret/app#api_token"
t_run "$N vault-shape malformed JSON" 2 "malformed_file|$FIX/vault-malformed.json" "" -- \
	errors vault "$FIX/vault-malformed.json" "secret/app#api_token"
t_run "$N vault-shape bad shape" 2 "malformed_file|$FIX/vault-badshape.json" "" -- \
	errors vault "$FIX/vault-badshape.json" "secret/app#api_token"
t_run "$N vault-shape missing path" 3 "path_missing|secret/missing" "" -- \
	errors vault "$FIX/vault.json" "secret/missing#api_token"
t_run "$N vault-shape missing key" 3 "missing|secret/app#absent" "" -- \
	errors vault "$FIX/vault.json" "secret/app#absent"
t_run "$N vault-shape non-string value" 2 "not_string|secret/app#port" "" -- \
	errors vault "$FIX/vault.json" "secret/app#port"
without_jq() {
	(
		# shellcheck disable=SC2123 # an empty search path is the point: jq must not be found
		PATH=/nonexistent
		errors vault "$FIX/vault.json" "secret/app#api_token"
	)
}
t_run "$N vault-shape missing jq" 3 "jq_missing|jq" "" -- without_jq

t_done live
