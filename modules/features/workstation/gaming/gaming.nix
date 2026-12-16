{ den, lib, ... }:

{
  den.aspects.gaming = {
    includes = [
      den.aspects.deadlock
      den.aspects.minecraft
      den.aspects.steam
    ];

    settings.extraLaunchers = lib.mkEnableOption "Enable extra launchers." // {
      default = true;
    };

    nixos =
      {
        self',
        inputs',
        host,
        pkgs,
        ...
      }:
      {
        hardware.steam-hardware.enable = true;
        hardware.xpadneo.enable = true;
        hardware.xone.enable = true;
        services.udev.packages = [ pkgs.game-devices-udev-rules ];

        environment.sessionVariables.PROTONPATH = "${inputs'.chaotic.packages.proton-cachyos-bin_edge.steamcompattool
        }";

        environment.systemPackages =
          with pkgs;
          [
            # tools
            mangohud

            # controller compat
            SDL2
          ]
          ++ lib.optionals host.settings.gaming.extraLaunchers [
            self'.packages.americas-launcher # community runner launcher
            heroic # epic games launcher
            umu-launcher # launch games with proton outside of steam
            faugus-launcher # gui for umu-launcher
            (lutris.override {
              extraPkgs = p: [
                inputs'.chaotic.packages.proton-ge-bin_edge.steamcompattool # instead of p.proton-ge-bin
                p.umu-launcher
                p.wine
              ];
            })
          ];
      };

    homeManager = { pkgs, ... }: {
      home.packages = with pkgs; [
        dolphin-emu # gamecube/wii emulator
        eden # switch emulator
      ];
    };
  };
}
