# Nix Template

Gated Nix flake starter: pinned `flake.lock`, package output, devShell and a thin
hexagonal secrets app (`SecretsPort`). The template is a tooling/CLI starter, not a
backend service: it has no persistence or API tier.

## Overview

What this template gives you:

- `flake.nix` with `packages.default`, `apps.secrets`, `devShells.default`, four
  test-tier checks and a `secrets-store` invariant check.
- `default.nix`: the `nix-template-hello` package build output.
- A bash CLI (`bin/secrets`) with one use case: `secrets secret check NAME`. It
  prints `NAME=<masked value>` and never prints a full secret value.
- A hexagonal core: pure functions in `lib/core.sh`, a `SecretsPort` contract in
  `lib/ports.sh`, two real adapters (`envfile` and `vault-shape`), and one
  composition root (`lib/composition.sh`).
- Four test tiers with positive (`UC-NIX-SECRETS-01`) and negative
  (`UC-NIX-SECRETS-N1`) scenarios, plus `flake.lock` pinning and a secrets/absolute-path
  scan gate.
- Fake fixtures only (`example-token-not-real`), never real credentials.

Stack: Nix flakes, nixpkgs `nixos-26.11`, bash 3.2+, `jq`. Supported systems:
`aarch64-darwin`, `aarch64-linux`, `x86_64-linux` (nixpkgs `nixos-26.11` drops
`x86_64-darwin`).

## Architecture

Hexagonal layout: the core depends on nothing external; the CLI reaches the
adapters only through `SecretsPort`; one composition root reads the environment.

![Class: nix-template flake, modules and apps](docs/diagrams/architecture.drawio.svg)

| Role | Path | Responsibility |
|---|---|---|
| Core: pure functions `core_mask`, `core_valid_env_key`, `core_parse_env_line`, `core_split_name`, `core_in_list` | `lib/core.sh` | Masking, validation, env-file grammar and list checks; no I/O, no environment. |
| Port `SecretsPort`: `<impl>_get <outvar> <name>` contract and dispatcher `secret_get` | `lib/ports.sh` | Adapter contract and error globals (`SECRETS_ERROR`, `SECRETS_ERROR_DETAIL`); dispatches to `${SECRETS_IMPL}_get`. |
| Adapter `envfile` (bash parser on the core grammar) | `lib/adapters/secrets_envfile.sh` | Reads `SECRETS_ENVFILE_PATH`; last assignment of a key wins. |
| Adapter `vault-shape` (jq) | `lib/adapters/secrets_vault_shape.sh` | Reads `SECRETS_VAULT_PATH` as Vault KV-v2-shaped JSON; checks `SECRETS_VAULT_ALLOWED`. |
| Composition root (only reader of the environment) | `lib/composition.sh` | `composition_wire` sets `SECRETS_IMPL` and adapter parameters from `SECRETS_BACKEND`, `SECRETS_FILE`, `SECRETS_ALLOWED_PATHS`. |
| Inbound adapter: CLI `secret check NAME`, error to exit code mapping | `bin/secrets` | `cli_main`, `cli_check`, `cli_message`, `cli_error`; prints only `core_mask` output. |
| Packaging: `apps.<system>.secrets` (`writeShellApplication`, `runtimeInputs = [ jq coreutils ]`, source `bin/` + `lib/` only) | `flake.nix` | Packaged app source excludes `tests/` and never references a secrets file. |
| Test tiers `UC-NIX-SECRETS-01` / `UC-NIX-SECRETS-N1`, shared assertions, fake fixtures | `tests/{unit,component,live,e2e}/`, `tests/helpers.sh`, `tests/fixtures/` | Four tiers, shared `t_eq`/`t_run` assertions, fake-only fixtures. |
| `nix-flake` composition root (inputs, packages, apps, devShells, checks) | `flake.nix` | Wires nixpkgs outputs, app source filesets, checks and formatter. |
| `nix-package` build output (`nix-template-hello`) | `default.nix` | Minimal `writeShellScriptBin` package used by `packages.default`. |
| `nix-shell` inbound contract (`nix develop`) | `flake.nix` (`devShells`) | Shell with `hello` and `jq` and a version shellHook. |
| Pinned input revisions and hashes | `flake.lock` | Pins `nixpkgs` by `rev` and `narHash`; checked by `scripts/check_lock.sh`. |

Non-goals: no `LocalePort` (the template has no user-facing runtime strings to
translate) and no `StorePort` (it has no persistence use case).

## Request and run/check flow

Primary use case: `nix run .#secrets -- secret check API_TOKEN` with the `envfile`
backend. The sequence shows the success operand, the wiring failure operand
(missing `SECRETS_FILE`, unknown backend) and the adapter failure operand
(validation, missing file/key, denied vault path or malformed data).

![Sequence: secret check with nix run](docs/diagrams/sequence.drawio.svg)

`nix flake check --all-systems` evaluates the flake outputs for every system and
runs the current system's checks: the four `tierCheck` derivations
(`secrets-unit`, `secrets-component`, `secrets-live`, `secrets-e2e`, the last
against the packaged app), `secrets-store` (fails if the fake value appears in the
app output/source or `.env` is in the flake source) and `default`, which builds
`packages.default`.

Diagram source files and exports:

| Diagram | Source | Export |
|---|---|---|
| Class: nix-template flake, modules and apps | `docs/diagrams/architecture.drawio` | `docs/diagrams/architecture.drawio.svg` |
| Sequence: secret check with nix run | `docs/diagrams/sequence.drawio` | `docs/diagrams/sequence.drawio.svg` |

## Quickstart and instructions

Requires Nix 2.36+ with flakes enabled
(`experimental-features = nix-command flakes`).

```sh
nix develop            # devShell with hello + jq
nix build              # ./result/bin/nix-template-hello
./result/bin/nix-template-hello
nix flake check
SECRETS_FILE=tests/fixtures/secrets.env nix run .#secrets -- secret check API_TOKEN
# API_TOKEN=exam****
```

`nix flake check --all-systems` evaluates `aarch64-darwin`, `aarch64-linux` and
`x86_64-linux`; checks build for the current system. `flake.lock` pins the
`nixpkgs` input; regenerate only with `nix flake lock` (and review the diff).

### Secrets configuration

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

`vault-shape` example with the fixture:

```sh
SECRETS_BACKEND=vault-shape \
SECRETS_FILE=tests/fixtures/vault.json \
SECRETS_ALLOWED_PATHS='secret/app,secret/missing' \
nix run .#secrets -- secret check 'secret/app#api_token'
# secret/app#api_token=exam****
```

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
value or if `.env` is part of the flake source. `.env.example` documents variable
names only; never commit real values.

For local development, create a gitignored `.env` with `KEY=VALUE` lines and point
`SECRETS_FILE` at its path; do not copy it into the repository's flake source or
pass it to `nix build`.

## Tests and gates

Plain bash scripts, bash 3.2 or later, `jq` on `PATH` for the live and e2e tiers.
Every test name starts with its scenario ID and tier, e.g.
`UC-NIX-SECRETS-01 unit mask long value keeps 4 characters`.

| Tier | Command | Scope |
|---|---|---|
| unit | `bash tests/unit/core_test.sh` | pure functions of `lib/core.sh`, no I/O |
| component | `bash tests/component/cli_test.sh` | `bin/secrets` use case and composition with a fake `SecretsPort` |
| live | `bash tests/live/adapters_test.sh` | real adapters on `tests/fixtures/` |
| e2e | `bash tests/e2e/secrets_test.sh [APP]` | the app as a subprocess; `APP` defaults to `bin/secrets` |

`bash tests/run.sh [APP]` runs all four. Each tier prints
`<tier> tests: N passed, 0 failed` and exits 0 when green. `nix flake check` runs
each tier as `checks.<system>.secrets-<tier>`, the e2e tier against the packaged app.

### Gates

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

Expected results: `flake.lock pinned: ok`; all four tiers green; `nix flake check`
green; `nix build` produces `./result/bin/nix-template-hello` printing
`Hello from nix-template`; the secrets run prints `API_TOKEN=exam****`;
`scripts/check_secrets.sh` prints `secrets check: ok` with zero findings;
`shellcheck` and `shfmt -d` exit 0.

Mutation testing is exempt and coverage is not applicable for this template; the
four test tiers carry every negative. CI (`.github/workflows/ci.yml`) runs on
`ubuntu-26.04` with `actions/checkout@v7.0.1` and `cachix/install-nix-action@v32.1.1`:
it runs `scripts/check_lock.sh`, the four tier scripts, `nix flake check --all-systems -L`,
`nix build`, the hello binary, the packaged secrets run, `nix develop --command hello --version`,
`scripts/check_secrets.sh`, and `shellcheck`/`shfmt -d` through
`nix shell --inputs-from . nixpkgs#shellcheck nixpkgs#shfmt`.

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

## Extension recipe

### Add a `SecretsPort` adapter (for example `mybackend`)

1. Create `lib/adapters/secrets_mybackend.sh` implementing the port contract
   `secrets_mybackend_get <outvar> <name>`:
   - validate/parse with `lib/core.sh` helpers where applicable;
   - on success set the outvar and return 0;
   - on failure set `SECRETS_ERROR` and `SECRETS_ERROR_DETAIL` (never a secret
     value) and return `CORE_EXIT_BAD_INPUT` (2), `CORE_EXIT_MISSING` (3) or
     `CORE_EXIT_DENIED` (4); denied paths print one audit line to stderr.
2. Source it from `lib/composition.sh` and add a `case` branch in
   `composition_wire` that sets `SECRETS_IMPL=secrets_mybackend` and its
   construction parameters from environment variables. Keep the environment read
   only in `lib/composition.sh`.
3. Add variables to `.env.example` (names only) and document them in the
   configuration table above. Update any `cli_message` error text only if you add
   a new error kind in `bin/secrets`.
4. Add fixture files under `tests/fixtures/` (fake values only) and live tests in
   `tests/live/adapters_test.sh` plus e2e tests in `tests/e2e/secrets_test.sh`
   covering success and negative cases (`UC-NIX-SECRETS-01` / `UC-NIX-SECRETS-N1`).
5. If the new backend runs under the packaged app, ensure runtime dependencies are
   in `runtimeInputs` in `flake.nix` and that no source/secret file enters
   `appSrc`. Keep `checks.<system>.secrets-store` green.
6. Run every gate in "Tests and gates", then export/update diagrams if the
   structure changed.

### Add a new CLI use case

1. Implement the use case function in `bin/secrets` (or a new module sourced by
   the composition root) and keep output values masked with `core_mask`.
2. Extend `cli_main` argument dispatch and update `cli_message`/`cli_error` for
   new failures; preserve exit codes 0/2/3/4.
3. Add unit tests for pure helpers in `tests/unit/core_test.sh`, component tests
   with the fake adapter in `tests/component/cli_test.sh`, live tests where a
   real adapter is needed, and e2e positive/negative cases in
   `tests/e2e/secrets_test.sh`.
4. Update the `apps.secrets` description in `flake.nix` if the command surface
   changes, then run all gates.

### Change a pure rule

Add or adjust the function in `lib/core.sh`, test both positive and negative cases
in `tests/unit/core_test.sh`, and keep `core_parse_env_line`'s grammar and return
codes unchanged unless the change is intentional and documented.

## Use recommendations

- **Use this template when** you need a small, gated Nix flake with a reproducible
  CLI app, hexagonal bash modules, runtime-read secrets and four test tiers that
  run locally and in CI. **Do not use it** for a service needing persistence, an
  HTTP API, or user-facing i18n; those are explicit non-goals here.
- **Do** keep the environment read in `lib/composition.sh` only; pass the
  `SECRETS_FILE` path at runtime and mask every value before printing.
- **Do** keep `lib/core.sh` pure (no I/O, no environment access) and add every new
  adapter behind `SecretsPort`, not by calling adapter functions from the CLI.
- **Do** keep fixtures fake (`example-token-not-real`), `.env` gitignored, and
  `.env.example` placeholder-only. Never write real secret values into Nix store
  inputs, tests, docs, or diagrams.
- **Don't** add a secrets file to the flake source or use `nix build` with
  `SECRETS_FILE` pointing at a file you did not intend to expose; `path:` flake
  references ignore `.gitignore`, so keep `.env` out of the source tree.
- **Workflow order:** edit core/port/adapter/composition, add tests per tier,
  update docs, run `bash tests/run.sh`, `bash scripts/check_lock.sh`,
  `bash scripts/check_secrets.sh`, `nix flake check --all-systems`, and the
  lint/format commands; regenerate diagram exports from their `.drawio` sources
  when diagrams change.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `secrets: SECRETS_FILE is not set` (exit 2) | `SECRETS_FILE` missing/empty | Set `SECRETS_FILE=/path/to/file` (eg. `tests/fixtures/secrets.env`). |
| `secrets: unknown SECRETS_BACKEND` (exit 2) | `SECRETS_BACKEND` is neither `envfile` nor `vault-shape` | Set `SECRETS_BACKEND=envfile` or `vault-shape` (or unset for `envfile`). |
| `secrets: secrets file not found: ...` (exit 3) | Path does not exist or is not a regular file | Fix `SECRETS_FILE` and re-run; do not copy the file into the flake source. |
| `secrets: malformed line N` (exit 2) | Syntax error in `envfile` at line `N` | Fix that line: `[export ]KEY=VALUE`, wholly quoted values or plain, no interpolation. |
| `secrets: malformed secrets file: ...` (exit 2) | `vault-shape` JSON is invalid or lacks the `{"path":{"data":{"data":...}}}` shape | Validate the JSON against the documented shape; `jq` stderr is intentionally suppressed so values are not echoed. |
| `secrets: secret path not found: ...` / `secret not found: ...` (exit 3) | Path or key absent | Add the entry or correct `NAME` (`<path>#<key>` for `vault-shape`). |
| `secrets: secret is not a string: ...` (exit 2) | Vault value is a number/object/bool | Store string values only in the vault fixture/backend. |
| `secrets: invalid secret name` (exit 2) | `envfile` name fails `[A-Za-z_][A-Za-z0-9_]*`, or vault name lacks `<path>#<key>` | Correct the name syntax. |
| `audit event=secret-denied path=<path>` (exit 4, no `secrets:` message) | Path not in `SECRETS_ALLOWED_PATHS` | Add the exact path to the comma list; partial matches do not count. |
| `secrets: jq not found` (exit 3) | `jq` missing from `PATH` | Use `nix run .#secrets` (runtime `jq`) or install `jq`; `nix develop` provides it. |
| `error: experimental Nix feature 'nix-command'/'flakes' is disabled` | Flakes not enabled | Enable `experimental-features = nix-command flakes` or set `NIX_CONFIG` as in the Docker runner. |
| `nix flake check` fails evaluating `x86_64-darwin` or another unsupported system | nixpkgs `nixos-26.11` drops `x86_64-darwin`; only the three listed systems are supported | Use a supported system or avoid `--all-systems` on unsupported hosts. |
| `invariant broken: a secret value is inside the app output` or `.env was copied into the store` | Secret/fixture value leaked into `bin/`, `lib/`, or `.env` is present in flake source | Remove the secret from source; keep `.env` out of the tree before running flake commands (`test ! -e .env`). |
| `flake.lock pinned` check fails | `flake.lock` missing `rev` or `narHash` | Regenerate with `nix flake lock`, review the diff, and re-run `bash scripts/check_lock.sh`. |
| `scripts/check_secrets.sh` reports findings | Real-looking credential pattern or absolute path in scanned files | Remove the value/path; use placeholders and relative paths. |
| `shellcheck`/`shfmt -d` failures | Shell lint or formatting drift | Fix reported lines and run `shfmt -w bin lib scripts tests` before re-running `shfmt -d`. |
| `permission denied` running `nix` inside Docker | Container volume or sandbox restriction | Re-run the documented Docker command with the repo mounted at `/work` and Nix config set via `NIX_CONFIG`. |

## License

Apache License 2.0. See [LICENSE](LICENSE) for the full terms.
