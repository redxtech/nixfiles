{
  den,
  inputs,
  lib,
  ...
}:

{
  den.homes.x86_64-linux."gabe@deck" = {
    pkgs = import inputs.nixpkgs {
      system = "x86_64-linux";
      config.allowUnfree = true;
    };
  };

  den.aspects."gabe@deck" = {
    includes = [
      den.aspects.cli
      den.aspects.nix-config
    ];

    homeManager =
      {
        config,
        pkgs,
        self',
        ...
      }:
      {
        targets.genericLinux.enable = true;

        home.backupFileExtension = "backup";
        home.sessionPath = [
          "$HOME/.local/bin"
          "$HOME/bin"
        ];

        nix.package = lib.mkDefault pkgs.nix;

        programs.fish.enable = true;

        # source Bazzite's /etc/bashrc before the interactive-only guard so non-interactive SSH (e.g. deploy-rs) keeps Nix on PATH
        programs.bash.bashrcExtra = ''
          if [ -f /etc/bashrc ]; then
            . /etc/bashrc
          fi
        '';

        # bazzite keeps /etc/shells immutable on ostree, so hand off interactive bash to nix's fish
        programs.bash.initExtra = ''
          if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} && $- == *i* ]]; then
            shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
            exec ${lib.getExe config.programs.fish.package} $LOGIN_OPTION
          fi
        '';

        # tools & aliases from cli.nixos that are not already in cli.homeManager
        home.packages = with pkgs; [
          curl
          fastfetch
          file
          killall
          openssl
          procps
          ps_mem
          wget
          self'.packages.portop
          self'.packages.ramwho
        ];

        home.shellAliases = {
          ls = lib.mkForce "eza --group-directories-first";
          cd = "z";
          hmsu = "${pkgs.nh}/bin/nh home switch --ask --update";
        };
      };
  };
}
