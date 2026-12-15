#!/usr/bin/env bash
# e2e tier: the real composition root run as a subprocess with a clean
# environment, on the fixture files.
# usage: bash tests/e2e/secrets_test.sh [APP]
#   APP  command under test: the packaged app (`nix run .#secrets` output), or
#        bin/secrets when omitted. The missing-jq case always runs bin/secrets,
#        because the packaged app puts jq on its own PATH.
set -u
# shellcheck source=../helpers.sh
. "${BASH_SOURCE[0]%/*}/../helpers.sh"
APP="${1:-$ROOT/bin/secrets}"

envfile() {
	env -i PATH="$PATH" SECRETS_BACKEND=envfile SECRETS_FILE="$1" "$APP" secret check "$2"
}

vault() {
	env -i PATH="$PATH" SECRETS_BACKEND=vault-shape SECRETS_FILE="$1" \
		SECRETS_ALLOWED_PATHS="secret/app,secret/missing" "$APP" secret check "$2"
}

P="UC-NIX-SECRETS-01 e2e"
t_run "$P envfile plain value is masked" 0 "API_TOKEN=exam****" "" -- envfile "$FIX/secrets.env" API_TOKEN
t_run "$P envfile export prefix" 0 "EXPORTED_TOKEN=exam****" "" -- envfile "$FIX/secrets.env" EXPORTED_TOKEN
t_run "$P envfile double quotes" 0 "DOUBLE_QUOTED=exam****" "" -- envfile "$FIX/secrets.env" DOUBLE_QUOTED
t_run "$P envfile single quotes" 0 "SINGLE_QUOTED=exam****" "" -- envfile "$FIX/secrets.env" SINGLE_QUOTED
t_run "$P envfile no interpolation" 0 "LITERAL=\$HOM****" "" -- envfile "$FIX/secrets.env" LITERAL
t_run "$P envfile short value fully masked" 0 "SHORT=****" "" -- envfile "$FIX/secrets.env" SHORT
t_run "$P envfile is the default backend" 0 "API_TOKEN=exam****" "" -- \
	env -i PATH="$PATH" SECRETS_FILE="$FIX/secrets.env" "$APP" secret check API_TOKEN
t_run "$P vault-shape allowed path" 0 "secret/app#api_token=exam****" "" -- \
	vault "$FIX/vault.json" "secret/app#api_token"

N="UC-NIX-SECRETS-N1 e2e"
t_run "$N usage error" 2 "" "usage" -- \
	env -i PATH="$PATH" SECRETS_FILE="$FIX/secrets.env" "$APP" secret check
t_run "$N empty name" 2 "" "invalid secret name" -- envfile "$FIX/secrets.env" ""
t_run "$N SECRETS_FILE unset" 2 "" "SECRETS_FILE is not set" -- \
	env -i PATH="$PATH" "$APP" secret check API_TOKEN
t_run "$N unknown backend" 2 "" "unknown SECRETS_BACKEND" -- \
	env -i PATH="$PATH" SECRETS_BACKEND=other SECRETS_FILE="$FIX/secrets.env" "$APP" secret check API_TOKEN
t_run "$N envfile invalid name" 2 "" "invalid secret name" -- envfile "$FIX/secrets.env" "BAD-NAME"
t_run "$N envfile malformed line" 2 "" "malformed line 3" -- envfile "$FIX/malformed.env" API_TOKEN
t_run "$N envfile unclosed quote" 2 "" "malformed line 1" -- envfile "$FIX/unclosed.env" API_TOKEN
t_run "$N envfile missing file" 3 "" "secrets file not found" -- envfile "$FIX/absent.env" API_TOKEN
t_run "$N envfile missing key" 3 "" "secret not found: MISSING" -- envfile "$FIX/secrets.env" MISSING
t_run "$N vault-shape name without key" 2 "" "invalid secret name" -- vault "$FIX/vault.json" "secret/app"
t_run "$N vault-shape denied path is audited" 4 "" "audit event=secret-denied path=secret/other" -- \
	vault "$FIX/vault.json" "secret/other#api_token"
t_run "$N vault-shape missing file" 3 "" "secrets file not found" -- vault "$FIX/absent.json" "secret/app#api_token"
t_run "$N vault-shape malformed JSON" 2 "" "malformed secrets file" -- \
	vault "$FIX/vault-malformed.json" "secret/app#api_token"
t_run "$N vault-shape bad shape" 2 "" "malformed secrets file" -- \
	vault "$FIX/vault-badshape.json" "secret/app#api_token"
t_run "$N vault-shape missing path" 3 "" "secret path not found: secret/missing" -- \
	vault "$FIX/vault.json" "secret/missing#api_token"
t_run "$N vault-shape missing key" 3 "" "secret not found: secret/app#absent" -- \
	vault "$FIX/vault.json" "secret/app#absent"
t_run "$N vault-shape non-string value" 2 "" "secret is not a string" -- \
	vault "$FIX/vault.json" "secret/app#port"
t_run "$N vault-shape missing jq" 3 "" "jq not found" -- \
	env -i PATH=/nonexistent SECRETS_BACKEND=vault-shape SECRETS_FILE="$FIX/vault.json" \
	SECRETS_ALLOWED_PATHS=secret/app "$BASH" "$ROOT/bin/secrets" secret check "secret/app#api_token"

t_done e2e
