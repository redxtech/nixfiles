{
  den.aspects.autostart = {
    homeManager =
      {
        config,
        pkgs,
        lib,
        ...
      }:
      let
        cfg = config.workstation.autostart;

        # some apps need to wait until the tray is ready before starting
        mkTrayAutostartService =
          {
            name,
            description,
            execStart,
          }:
          lib.nameValuePair name {
            Unit = {
              Description = description;
              After = [ "noctalia.service" ];
              PartOf = [ "graphical-session.target" ];
            };

            Service = {
              ExecStartPre = "${lib.getExe' pkgs.glib "gdbus"} wait --session org.kde.StatusNotifierWatcher";
              ExecStart = execStart;
              Restart = "on-failure";
              TimeoutStartSec = "30s";
            };

            Install.WantedBy = [ "noctalia.service" ];
          };

        trayAutostartApps = [
          {
            name = "bitwarden";
            description = "Bitwarden";
            execStart = lib.getExe pkgs.bitwarden-desktop;
          }
          {
            name = "super-productivity";
            description = "Super Productivity";
            execStart = "${lib.getExe pkgs.flatpak} run com.super_productivity.SuperProductivity";
          }
        ];
      in
      {
        options.workstation.autostart = {
          commands = lib.mkOption {
            type = lib.types.listOf (lib.types.nonEmptyListOf lib.types.str);
            default = [ ];
            description = "Commands to start with the compositor, each as an argument vector.";
          };

          networkMounts = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to mount remote filesystems at graphical login.";
          };

          spotify = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to start Spotifast at graphical login.";
          };

          thunderbird = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to start Thunderbird at graphical login.";
          };
        };

        config = {
          # the session starts XDG desktop entries through xdg-desktop-autostart.target
          xdg.autostart.enable = true;

          systemd.user.services = builtins.listToAttrs (map mkTrayAutostartService trayAutostartApps);

          workstation.autostart.commands = [
            [ (lib.getExe config.programs.obsidian.package) ]
          ]
          ++ lib.optional cfg.networkMounts [
            (lib.getExe pkgs.sftpman)
            "mount_all"
          ]
          ++ lib.optional cfg.spotify [ (lib.getExe pkgs.spotifast) ]
          ++ lib.optional cfg.thunderbird [ (lib.getExe config.programs.thunderbird.package) ];
        };
      };
  };
}
