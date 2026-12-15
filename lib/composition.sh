# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# composition root: the only module that reads the environment. Sources core,
# ports and adapters, then wires one SecretsPort adapter.
#   SECRETS_BACKEND=envfile|vault-shape (default envfile), SECRETS_FILE,
#   SECRETS_ALLOWED_PATHS (comma list, vault-shape only)

COMPOSITION_LIB_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
# shellcheck source=core.sh
. "$COMPOSITION_LIB_DIR/core.sh"
# shellcheck source=ports.sh
. "$COMPOSITION_LIB_DIR/ports.sh"
# shellcheck source=adapters/secrets_envfile.sh
. "$COMPOSITION_LIB_DIR/adapters/secrets_envfile.sh"
# shellcheck source=adapters/secrets_vault_shape.sh
. "$COMPOSITION_LIB_DIR/adapters/secrets_vault_shape.sh"

composition_wire() {
	# usage: composition_wire
	# Sets SECRETS_IMPL and its construction parameters. Returns 2 with
	# COMPOSITION_ERROR set when SECRETS_FILE is unset or the backend is unknown.
	COMPOSITION_ERROR=""
	if [ -z "${SECRETS_FILE:-}" ]; then
		COMPOSITION_ERROR="SECRETS_FILE is not set"
		return "$CORE_EXIT_BAD_INPUT"
	fi
	case "${SECRETS_BACKEND:-envfile}" in
	envfile)
		SECRETS_IMPL=secrets_envfile
		SECRETS_ENVFILE_PATH="$SECRETS_FILE"
		;;
	vault-shape)
		SECRETS_IMPL=secrets_vault_shape
		SECRETS_VAULT_PATH="$SECRETS_FILE"
		SECRETS_VAULT_ALLOWED="${SECRETS_ALLOWED_PATHS:-}"
		;;
	*)
		COMPOSITION_ERROR="unknown SECRETS_BACKEND"
		return "$CORE_EXIT_BAD_INPUT"
		;;
	esac
}
