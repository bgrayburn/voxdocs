{ pkgs, lib, config, inputs, ... }:

let
  isBuilding = config.container.isBuilding;
  node = inputs.node-nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system}.nodejs-slim_26;
  nodeVersion = lib.removeSuffix "\n" (builtins.readFile ./.node-version);
in 
{
  processes.client.exec = "pnpm dev --host";
  processes.server.exec = "pnpm --dir server dev";

  scripts.build.exec = "rm -rf $DEVENV_ROOT/dist && build-server && build-client";
  scripts.build-server.exec = "pnpm --dir server build";
  scripts.build-client.exec = "pnpm build";
  scripts.prod-serve.exec = "ENV=prod node ./dist/server.mjs";
  scripts.deploy.exec = "devenv container copy voxdocs && flyctl deploy";

  # https://devenv.sh/languages/
  languages.typescript.enable = !isBuilding;
  languages.javascript = {
    enable = true;
    package = assert node.version == nodeVersion; node;
    # Corepack's downloaded native pnpm binary cannot run directly on NixOS.
    pnpm.enable = true;
    pnpm.package = pkgs.callPackage ./pnpm.nix {};
  };

  enterShell = if !isBuilding then ''
    pnpm --dir "$DEVENV_ROOT" install --frozen-lockfile
    pnpm --dir "$DEVENV_ROOT/server" install --frozen-lockfile
  '' else "";

  packages = with pkgs; [] ++ lib.optionals (!isBuilding) [
    gh
    flyctl
  ] ++ lib.optionals (isBuilding) [
    cacert
  ];

  scripts.github.exec = "gh repo view -w";

  # https://devenv.sh/pre-commit-hooks/
  pre-commit.hooks.prettier.enable = !isBuilding;
  pre-commit.hooks.eslint.enable = !isBuilding;

  containers."voxdocs".name = "voxdocs";
  containers."voxdocs".registry = "docker://registry.fly.io/";
  containers."voxdocs".copyToRoot = ./dist;
  containers."voxdocs".startupCommand = "node server.mjs";
  containers."voxdocs".defaultCopyArgs = [
    "--dest-creds"
    "x:\"$(${pkgs.flyctl}/bin/flyctl auth token)\""
  ];

  dotenv.enable = !isBuilding;
  delta.enable = !isBuilding;

  # See full reference at https://devenv.sh/reference/options/
}
