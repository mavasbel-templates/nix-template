# Nix Template

Gated Nix flake starter: pinned `flake.lock`, package output, devShell.

## Quickstart

```sh
nix develop            # devShell with hello + jq
nix build              # ./result/bin/nix-template-hello
./result/bin/nix-template-hello
nix flake check
```

## Gates

```sh
nix flake check
nix build
nix develop --command hello --version
bash scripts/check_secrets.sh
```

Requires Nix 2.36+ with flakes enabled (`experimental-features = nix-command flakes`).
`flake.lock` pins the `nixpkgs` input; regenerate only with `nix flake lock`.

## Layout

- `flake.nix` — `nix-flake` composition root (inputs, packages, devShells, checks)
- `default.nix` — `nix-package` build output (minimal `nix-template-hello`)
- `devShell` — `nix-shell` inbound contract (`nix develop`)
- `flake.lock` — pinned input revisions and hashes
