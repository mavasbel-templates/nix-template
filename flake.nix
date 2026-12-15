{
  description = "Gated Nix flake template (placeholder)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-darwin"
        "x86_64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      inherit (nixpkgs.lib) fileset;
      # The app gets only bin/ and lib/; tests/ (with the fake fixtures) enters only the checks.
      # Secret files are read at runtime by path, never copied into the store.
      appSrc = fileset.toSource {
        root = ./.;
        fileset = fileset.unions [
          ./bin
          ./lib
        ];
      };
      testSrc = fileset.toSource {
        root = ./.;
        fileset = fileset.unions [
          ./bin
          ./lib
          ./tests
        ];
      };
      secretsApp =
        pkgs:
        pkgs.writeShellApplication {
          name = "secrets";
          runtimeInputs = [
            pkgs.jq
            pkgs.coreutils
          ];
          text = ''exec ${pkgs.bash}/bin/bash ${appSrc}/bin/secrets "$@"'';
        };
      # One check per test tier: tierCheck pkgs <tier> <script> <arguments>.
      tierCheck =
        pkgs: tier: script: args:
        pkgs.runCommand "secrets-${tier}"
          {
            nativeBuildInputs = [
              pkgs.bash
              pkgs.jq
            ];
          }
          ''
            bash ${testSrc}/tests/${tier}/${script} ${args}
            touch $out
          '';
    in
    {
      packages = forAllSystems (pkgs: {
        default = pkgs.callPackage ./default.nix { };
      });

      apps = forAllSystems (pkgs: {
        secrets = {
          type = "app";
          program = "${secretsApp pkgs}/bin/secrets";
          meta.description = "SecretsPort CLI: secret check NAME prints the masked value";
        };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.hello
            pkgs.jq
          ];
          shellHook = ''
            echo "nix-template devShell: $(hello --version | head -1)"
          '';
        };
      });

      checks = forAllSystems (pkgs: {
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        # UC-NIX-SECRETS-01 / UC-NIX-SECRETS-N1 in the four tiers; e2e runs the packaged app.
        secrets-unit = tierCheck pkgs "unit" "core_test.sh" "";
        secrets-component = tierCheck pkgs "component" "cli_test.sh" "";
        secrets-live = tierCheck pkgs "live" "adapters_test.sh" "";
        secrets-e2e = tierCheck pkgs "e2e" "secrets_test.sh" "${secretsApp pkgs}/bin/secrets";
        # Invariant: no secret value in the app output, no .env in the flake source.
        secrets-store = pkgs.runCommand "secrets-store" { } ''
          if grep -r example-token-not-real ${secretsApp pkgs} ${appSrc}; then
            echo "invariant broken: a secret value is inside the app output" >&2
            exit 1
          fi
          if [ -e ${self}/.env ]; then
            echo "invariant broken: .env was copied into the store" >&2
            exit 1
          fi
          echo "no secret value in the app output or the flake source: ok"
          touch $out
        '';
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-rfc-style);
    };
}
