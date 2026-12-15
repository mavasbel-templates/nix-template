# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# core: pure functions. No I/O, no environment, no side effect on source.
# Results go to a caller-named variable (first argument) or to CORE_* globals.
# Return codes: 0 ok, 2 bad input. Runs on bash 3.2 and later.

CORE_EXIT_BAD_INPUT=2
CORE_EXIT_MISSING=3
CORE_EXIT_DENIED=4

core_mask() {
	# usage: core_mask <outvar> <value>
	# First 4 characters plus **** when the value is longer than 8, else ****.
	if [ "${#2}" -gt 8 ]; then
		printf -v "$1" '%s****' "${2:0:4}"
	else
		printf -v "$1" '****'
	fi
}

core_valid_env_key() {
	# usage: core_valid_env_key <name>; 0 when it matches [A-Za-z_][A-Za-z0-9_]*
	local __pattern='^[A-Za-z_][A-Za-z0-9_]*$'
	[[ "$1" =~ $__pattern ]]
}

core_parse_env_line() {
	# usage: core_parse_env_line <line>
	# Sets CORE_KIND=skip for blank and # comment lines, else CORE_KIND=pair with
	# CORE_KEY and CORE_VALUE. Grammar: [export ]KEY=VALUE, VALUE plain or wholly
	# single or double quoted, no interpolation. Returns 2 on a malformed line.
	local __line="${1%$'\r'}" __value
	local __skip='^[[:space:]]*(#.*)?$'
	local __assignment='^(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$'
	local __double='^"[^"]*"$' __single="^'[^']*'$"
	CORE_KIND=skip
	CORE_KEY=""
	CORE_VALUE=""
	if [[ "$__line" =~ $__skip ]]; then
		return 0
	fi
	if ! [[ "$__line" =~ $__assignment ]]; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
	CORE_KEY="${BASH_REMATCH[2]}"
	__value="${BASH_REMATCH[3]}"
	case "$__value" in
	\"*)
		[[ "$__value" =~ $__double ]] || return "$CORE_EXIT_BAD_INPUT"
		__value="${__value:1:${#__value}-2}"
		;;
	\'*)
		[[ "$__value" =~ $__single ]] || return "$CORE_EXIT_BAD_INPUT"
		__value="${__value:1:${#__value}-2}"
		;;
	esac
	CORE_KIND=pair
	CORE_VALUE="$__value"
}

core_split_name() {
	# usage: core_split_name <path#key>; sets CORE_PATH and CORE_KEY.
	# Returns 2 unless both parts are non-empty.
	CORE_PATH=""
	CORE_KEY=""
	[[ "$1" == ?*'#'?* ]] || return "$CORE_EXIT_BAD_INPUT"
	CORE_PATH="${1%%#*}"
	CORE_KEY="${1#*#}"
}

core_in_list() {
	# usage: core_in_list <item> <comma list>; 0 when item is one of the entries
	case ",$2," in
	*",$1,"*) return 0 ;;
	esac
	return 1
}
