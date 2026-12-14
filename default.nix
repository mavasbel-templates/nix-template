# nix-package: minimal build output for the flake template.
{ writeShellScriptBin }:
writeShellScriptBin "nix-template-hello" ''
  echo "Hello from nix-template"
''
