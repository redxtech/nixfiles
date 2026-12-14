{
  inputs,
  lib,
  self,
  ...
}:

{
  # deploy-rs

  flake.deploy.nodes =
    builtins.mapAttrs (name: value: {
      hostname = name;
      sshUser = "root";
      fastConnection = true;
      remoteBuild = false;
      skipChecks = true;
      profiles.system.path =
        inputs.deploy-rs.lib.${value.pkgs.stdenv.hostPlatform.system}.activate.nixos
          value;
    }) self.nixosConfigurations
    // lib.mapAttrs' (
      name: value:
      let
        parts = lib.splitString "@" name;
        user = builtins.elemAt parts 0;
        hostname = builtins.elemAt parts 1;
      in
      lib.nameValuePair hostname {
        inherit hostname;
        sshUser = user;
        fastConnection = true;
        remoteBuild = false;
        skipChecks = true;
        profiles.home-manager = {
          inherit user;
          path = inputs.deploy-rs.lib.${value.pkgs.stdenv.hostPlatform.system}.activate.home-manager value;
        };
      }
    ) (lib.filterAttrs (name: _: lib.hasInfix "@" name) self.homeConfigurations);

  perSystem =
    {
      inputs',
      pkgs,
      lib,
      ...
    }:
    {
      apps.deploy = {
        type = "app";
        program = pkgs.writeShellApplication {
          name = "deploy";
          runtimeInputs = [ inputs'.deploy-rs.packages.deploy-rs ];
          text = ''
            deploy --targets ".#''${1-$(hostname)}"
          '';
        };
        meta.description = "Deploy configurations to a remote machine";
      };
    };

  flake-file.inputs.deploy-rs = {
    url = "github:serokell/deploy-rs";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
