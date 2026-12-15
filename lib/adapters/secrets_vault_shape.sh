# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# SecretsPort adapter: a JSON file shaped like Vault KV-v2 read responses,
# {"<path>": {"data": {"data": {"<key>": "<value>"}, "metadata": {...}}}}.
# Secret name is <path>#<key>. Reads the file with jq; no network, no SDK.
# Construction parameters: SECRETS_VAULT_PATH, SECRETS_VAULT_ALLOWED (comma list).

SECRETS_VAULT_QUERY='
if type != "object" or (all(.[]; type == "object" and (.data | type) == "object"
	and (.data.data | type) == "object") | not) then "malformed_file"
elif has($p) | not then "path_missing"
elif .[$p].data.data | has($k) | not then "missing"
elif (.[$p].data.data[$k] | type) != "string" then "not_string"
else "ok:" + .[$p].data.data[$k] + "."
end'

secrets_vault_shape_get() {
	# usage: secrets_vault_shape_get <outvar> <path#key>
	local __out="$1" __name="$2" __file="$SECRETS_VAULT_PATH" __path __result
	if ! core_split_name "$__name"; then
		SECRETS_ERROR=invalid_name
		SECRETS_ERROR_DETAIL="expected <path>#<key>"
		return "$CORE_EXIT_BAD_INPUT"
	fi
	__path="$CORE_PATH"
	if ! core_in_list "$__path" "$SECRETS_VAULT_ALLOWED"; then
		printf 'audit event=secret-denied path=%s\n' "$__path" >&2
		SECRETS_ERROR=denied
		SECRETS_ERROR_DETAIL="$__path"
		return "$CORE_EXIT_DENIED"
	fi
	if [ ! -f "$__file" ]; then
		SECRETS_ERROR=file_missing
		SECRETS_ERROR_DETAIL="$__file"
		return "$CORE_EXIT_MISSING"
	fi
	if ! command -v jq >/dev/null 2>&1; then
		SECRETS_ERROR=jq_missing
		SECRETS_ERROR_DETAIL=jq
		return "$CORE_EXIT_MISSING"
	fi
	# jq stderr is dropped: a parse error message can quote file content.
	__result="$(jq -j --arg p "$__path" --arg k "$CORE_KEY" "$SECRETS_VAULT_QUERY" "$__file" 2>/dev/null)" ||
		__result=malformed_file
	case "$__result" in
	ok:*)
		__result="${__result#ok:}"
		printf -v "$__out" '%s' "${__result%.}"
		return 0
		;;
	malformed_file)
		SECRETS_ERROR=malformed_file
		SECRETS_ERROR_DETAIL="$__file"
		return "$CORE_EXIT_BAD_INPUT"
		;;
	path_missing)
		SECRETS_ERROR=path_missing
		SECRETS_ERROR_DETAIL="$__path"
		return "$CORE_EXIT_MISSING"
		;;
	missing)
		SECRETS_ERROR=missing
		SECRETS_ERROR_DETAIL="$__name"
		return "$CORE_EXIT_MISSING"
		;;
	esac
	SECRETS_ERROR=not_string
	SECRETS_ERROR_DETAIL="$__name"
	return "$CORE_EXIT_BAD_INPUT"
}
