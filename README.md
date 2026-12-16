# Nix Template

Gated Nix flake starter: pinned `flake.lock`, package output, devShell and a thin
secrets app (`SecretsPort`).

## Quickstart

```sh
nix develop            # devShell with hello + jq
nix build              # ./result/bin/nix-template-hello
./result/bin/nix-template-hello
nix flake check
SECRETS_FILE=tests/fixtures/secrets.env nix run .#secrets -- secret check API_TOKEN
# API_TOKEN=exam****
```

Requires Nix 2.36+ with flakes enabled (`experimental-features = nix-command flakes`).
Systems: `aarch64-darwin`, `aarch64-linux`, `x86_64-linux` (nixpkgs `nixos-26.11`, which
drops `x86_64-darwin`). `nix flake check --all-systems` evaluates all three and builds
the checks for the current system only.
`flake.lock` pins the `nixpkgs` input; regenerate only with `nix flake lock`.

## Secrets

`nix run .#secrets -- secret check NAME` prints `NAME=<masked value>`: the first 4
characters plus `****` when the value is longer than 8 characters, else `****`.
The full value is never printed.

| Variable | Meaning |
|---|---|
| `SECRETS_BACKEND` | `envfile` (default) or `vault-shape` |
| `SECRETS_FILE` | path of the secrets file, read at runtime |
| `SECRETS_ALLOWED_PATHS` | comma list of allowed vault paths (`vault-shape` only) |

- `envfile`: lines `KEY=VALUE`, optional `export `, `#` comments, blank lines,
  single or double quoted values, no interpolation.
- `vault-shape`: JSON shaped like a KV-v2 read response per path,
  `{"<path>": {"data": {"data": {"<key>": "<value>"}, "metadata": {"version": 1}}}}`;
  `NAME` is `<path>#<key>`. No network.

| Exit | Meaning |
|---|---|
| 0 | success |
| 2 | bad input: invalid name, malformed line (line number only), malformed JSON or shape, non-string value, unset `SECRETS_FILE`, unknown backend, usage |
| 3 | missing file, missing name or path, `jq` not on `PATH` |
| 4 | path not in `SECRETS_ALLOWED_PATHS`; stderr gets `audit event=secret-denied path=<path>` |

**Invariant: no secret value is ever placed in the Nix store.** The app reads
`SECRETS_FILE` by path at runtime; the flake never references a secrets file;
`.env` is gitignored, so a git flake reference never copies it; the fixtures in
`tests/fixtures/` hold only the fake value `example-token-not-real`. The
`checks.<system>.secrets-store` derivation fails if the app output contains the fake
value or if `.env` is part of the flake source.

## Architecture

Hexagonal layout: the core depends on nothing external; the CLI reaches the
adapters only through `SecretsPort`; one composition root reads the environment.

| Role | Path |
|---|---|
| Core: pure functions `core_mask`, `core_valid_env_key`, `core_parse_env_line`, `core_split_name`, `core_in_list` | `lib/core.sh` |
| Port `SecretsPort`: `<impl>_get <outvar> <name>` contract and dispatcher `secret_get` | `lib/ports.sh` |
| Adapter `envfile` (bash parser on the core grammar) | `lib/adapters/secrets_envfile.sh` |
| Adapter `vault-shape` (jq) | `lib/adapters/secrets_vault_shape.sh` |
| Composition root (only reader of the environment) | `lib/composition.sh` |
| Inbound adapter: CLI `secret check NAME`, error to exit code mapping | `bin/secrets` |
| Packaging: `apps.<system>.secrets` (`writeShellApplication`, `runtimeInputs = [ jq coreutils ]`, source `bin/` + `lib/` only) | `flake.nix` |
| Test tiers `UC-NIX-SECRETS-01` / `UC-NIX-SECRETS-N1`, shared assertions, fake fixtures | `tests/{unit,component,live,e2e}/`, `tests/helpers.sh`, `tests/fixtures/` |
| `nix-flake` composition root (inputs, packages, apps, devShells, checks) | `flake.nix` |
| `nix-package` build output (`nix-template-hello`) | `default.nix` |
| `nix-shell` inbound contract (`nix develop`) | `flake.nix` (`devShells`) |
| Pinned input revisions and hashes | `flake.lock` |

Non-goals: no `LocalePort` (the template has no user-facing runtime strings to
translate) and no `StorePort` (it has no persistence use case).

## Tests

Plain bash scripts, bash 3.2 or later, `jq` on `PATH` for the live and e2e tiers.
Every test name starts with its scenario ID and tier, e.g.
`UC-NIX-SECRETS-01 unit mask long value keeps 4 characters`.

| Tier | Command | Scope |
|---|---|---|
| unit | `bash tests/unit/core_test.sh` | pure functions of `lib/core.sh`, no I/O |
| component | `bash tests/component/cli_test.sh` | `bin/secrets` use case and composition with a fake `SecretsPort` |
| live | `bash tests/live/adapters_test.sh` | real adapters on `tests/fixtures/` |
| e2e | `bash tests/e2e/secrets_test.sh [APP]` | the app as a subprocess; `APP` defaults to `bin/secrets` |

`bash tests/run.sh [APP]` runs all four. `nix flake check` runs each tier as
`checks.<system>.secrets-<tier>`, the e2e tier against the packaged app.

## Gates

```sh
bash scripts/check_lock.sh            # UC-NIX-01/UC-NIX-N1: flake.lock pinned
bash tests/run.sh                     # four test tiers
nix flake check --all-systems         # package, four tiers, no-secret-in-store check
nix build && ./result/bin/nix-template-hello
SECRETS_FILE=tests/fixtures/secrets.env nix run .#secrets -- secret check API_TOKEN
nix develop --command hello --version
bash scripts/check_secrets.sh         # secret scan + absolute paths: 0 findings
shellcheck -S warning bin/secrets lib/*.sh lib/adapters/*.sh scripts/*.sh tests/*.sh tests/*/*.sh
shfmt -d bin lib scripts tests
```

Mutation testing is exempt and coverage is not applicable for this template; the
four test tiers carry every negative.

### Without a local Nix: Docker runner

```sh
test ! -e .env && docker run --rm -v "$PWD":/work -w /work \
  -e NIX_CONFIG='experimental-features = nix-command flakes' \
  nixos/nix@sha256:c6d705b3a31501522d4492c4c136d785618a593ea0f30a6be1cbf3e5d8e0fc90 \
  sh -c 'nix flake check --all-systems path:/work && nix build path:/work --out-link /tmp/result &&
    SECRETS_FILE=tests/fixtures/secrets.env nix run path:/work#secrets -- secret check API_TOKEN'
```

`path:/work` makes uncommitted files visible to the flake; `test ! -e .env`
keeps a local `.env` out of the store, because `path:` ignores `.gitignore`.
