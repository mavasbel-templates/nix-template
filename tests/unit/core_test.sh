#!/usr/bin/env bash
# Unit tier: the pure functions of lib/core.sh. No file, no environment, no jq.
# usage: bash tests/unit/core_test.sh
# shellcheck disable=SC2154 # CORE_* globals are set by the sourced core
set -u
# shellcheck source=../helpers.sh
. "${BASH_SOURCE[0]%/*}/../helpers.sh"
# shellcheck source=../../lib/core.sh
. "$ROOT/lib/core.sh"

P="UC-NIX-SECRETS-01 unit"
N="UC-NIX-SECRETS-N1 unit"

core_mask m "$FAKE"
t_eq "$P mask long value keeps 4 characters" "exam****" "$m"
core_mask m "123456789"
t_eq "$P mask 9 characters keeps 4" "1234****" "$m"
core_mask m "12345678"
t_eq "$P mask 8 characters fully masked" "****" "$m"
core_mask m ""
t_eq "$P mask empty value" "****" "$m"

t_run "$P valid env key" 0 "" "" -- core_valid_env_key _API_TOKEN9
t_run "$N invalid env key with dash" 1 "" "" -- core_valid_env_key BAD-NAME
t_run "$N invalid env key leading digit" 1 "" "" -- core_valid_env_key 9KEY
t_run "$N invalid env key empty" 1 "" "" -- core_valid_env_key ""

parse() {
	# usage: parse <line>; prints kind|key|value
	core_parse_env_line "$1" || return
	printf '%s|%s|%s' "$CORE_KIND" "$CORE_KEY" "$CORE_VALUE"
}
t_run "$P parse plain pair" 0 "pair|A|v1" "" -- parse "A=v1"
t_run "$P parse export prefix" 0 "pair|A|v1" "" -- parse "export   A=v1"
t_run "$P parse double quotes" 0 "pair|A|x y" "" -- parse 'A="x y"'
t_run "$P parse single quotes no interpolation" 0 'pair|A|$HOME' "" -- parse "A='\$HOME'"
t_run "$P parse empty value" 0 "pair|A|" "" -- parse "A="
t_run "$P parse strips carriage return" 0 "pair|A|v1" "" -- parse $'A=v1\r'
t_run "$P parse blank line" 0 "skip||" "" -- parse "   "
t_run "$P parse comment line" 0 "skip||" "" -- parse "  # A=v1"
t_run "$N parse line without equals" 2 "" "" -- parse "not a valid line"
t_run "$N parse invalid key" 2 "" "" -- parse "BAD-KEY=v"
t_run "$N parse unclosed double quote" 2 "" "" -- parse 'A="v'
t_run "$N parse unclosed single quote" 2 "" "" -- parse "A='v"
t_run "$N parse text after closing quote" 2 "" "" -- parse 'A="v" x'

split() {
	core_split_name "$1" || return
	printf '%s|%s' "$CORE_PATH" "$CORE_KEY"
}
t_run "$P split path and key" 0 "secret/app|api_token" "" -- split "secret/app#api_token"
t_run "$P split keeps later hashes in key" 0 "a|b#c" "" -- split "a#b#c"
t_run "$N split without hash" 2 "" "" -- split "secret/app"
t_run "$N split empty path" 2 "" "" -- split "#key"
t_run "$N split empty key" 2 "" "" -- split "secret/app#"

t_run "$P list contains first entry" 0 "" "" -- core_in_list a "a,b"
t_run "$P list contains last entry" 0 "" "" -- core_in_list b "a,b"
t_run "$N list partial match is not a match" 1 "" "" -- core_in_list secret/ap "secret/app"
t_run "$N list empty" 1 "" "" -- core_in_list a ""

t_done unit
