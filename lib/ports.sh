# shellcheck shell=bash
# ports: the function contract adapters implement. The composition root sets
# SECRETS_IMPL to an adapter's function prefix; the dispatcher holds no logic.

# SecretsPort
#   <impl>_get <outvar> <name>
#     Puts the secret value into <outvar>; callers print only core_mask of it.
#     0 ok; 2 invalid name or malformed source; 3 missing file, path, key or jq;
#     4 denied path, after one stderr line "audit event=secret-denied path=<path>".
#   On failure sets SECRETS_ERROR (invalid_name | malformed_line | file_missing |
#   malformed_file | path_missing | missing | not_string | jq_missing | denied)
#   and SECRETS_ERROR_DETAIL (name, path, line number or hint; never a value).
secret_get() { "${SECRETS_IMPL:?}_get" "$@"; }
