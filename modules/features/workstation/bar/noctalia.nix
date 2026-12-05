{ den, inputs, ... }:

{
  den.aspects.bar = {
    includes = [
      den.aspects.noctalia-plugins
      den.aspects.idle-inhibit
    ];

    nixos = {
      imports = [ inputs.noctalia.nixosModules.default ];

      # to make noctalia’s wifi, bluetooth, power-profile, and battery features available
      # TODO: enable gnome evolution data server for calendar support
      programs.noctalia.enable = true;
      programs.noctalia.recommendedServices.enable = true;
    };

    homeManager =
      {
        config,
        host,
        pkgs,
        lib,
        ...
      }:
      let
        umbriel = lib.getExe config.programs.umbriel.package;
        baseSettings = builtins.fromTOML (builtins.readFile ./noctalia-config.toml);
        hostSettings =
          if host.settings.workstation.isLaptop then
            baseSettings
            // {
              bar = baseSettings.bar // {
                Primary = baseSettings.bar.Primary // {
                  end = lib.remove "custom_button_headphone_fix" baseSettings.bar.Primary.end;
                };
              };
              widget = builtins.removeAttrs baseSettings.widget [ "custom_button_headphone_fix" ];
            }
          else
            lib.recursiveUpdate baseSettings {
              widget.custom_button_headphone_fix.actions = {
                left = "exec ${lib.getExe config.scripts.scripts.fix-bluetooth}";
              };
            };
      in
      {
        imports = [ inputs.noctalia.homeModules.default ];

        home.packages =
          with pkgs;
          [
            fastfetch # for system information
          ]
          ++ lib.optionals host.settings.workstation.isLaptop (
            with pkgs;
            [
              ddcutil # brightness controls
            ]
          );

        programs.noctalia = {
          enable = true;

          systemd.enable = true;

          settings = lib.recursiveUpdate hostSettings {
            hot_corners.top_left.command = "${umbriel} msg overview-toggle";
            widget.workspaces.actions = {
              scroll_left = "exec ${umbriel} msg window-focus-left";
              scroll_right = "exec ${umbriel} msg window-focus-right";
            };

            shell = {
              avatar_path = "${config.home.homeDirectory}/.face";
              clipboard_image_action_command = "${lib.getExe pkgs.satty} -f {path}";
              session.actions = map (
                action:
                action
                // lib.optionalAttrs (lib.hasPrefix "systemctl " (action.command or "")) {
                  command = "${pkgs.systemd}/bin/${action.command}";
                }
              ) hostSettings.shell.session.actions;
              screenshot.directory = "${config.xdg.userDirs.pictures}/Screenshots";
            };

            wallpaper =
              let
                wp_dir = "${config.xdg.userDirs.pictures}/Wallpaper";
              in
              {
                directory = wp_dir;
                default.path = "${wp_dir}/new_beginning_4k.png";
                last.path = "${wp_dir}/new_beginning_4k.png";
                monitors.DP-1.path = "${wp_dir}/new_beginning_4k.png";
                monitors.DP-2.path = "${wp_dir}/new_beginning_4k.png";
                monitors.Virtual-1.path = "${wp_dir}/new_beginning_4k.png";
              };

            lockscreen_widgets = builtins.fromTOML (
              builtins.readFile ./lockscreen-widgets/${host.hostName}.toml
            );
          };
        };

        sops.secrets = {
          bitwarden = {
            sopsFile = ../../../../secrets/users/gabe/noctalia.yaml;
            path = config.xdg.configHome + "/noctalia/bitwarden.toml";
          };
          hassio = {
            sopsFile = ../../../../secrets/users/gabe/noctalia.yaml;
            path = config.xdg.configHome + "/noctalia/hassio.toml";
          };
        };
      };
  };

  # polling must outlast voyager's five-second GPU autosuspend delay
  den.aspects.voyager.homeManager.programs.noctalia.settings.system.monitor.gpu_poll_seconds = 15.0;

  # allow exporting noctalia config to a file
  perSystem =
    { pkgs, lib, ... }:
    {
      apps.write-noctalia = {
        type = "app";
        program = pkgs.writeShellApplication {
          name = "write-noctalia";
          runtimeInputs = with pkgs; [
            inputs.noctalia.packages.${stdenv.hostPlatform.system}.default
            yq-go
          ];
          text = ''
            noctalia config export > ~/Code/nixfiles/modules/features/workstation/bar/noctalia-config.toml
            noctalia config export | yq -p toml -o toml '.lockscreen_widgets' > ~/Code/nixfiles/modules/features/workstation/bar/lockscreen-widgets/"$(hostname).toml"
          '';
        };
        meta.description = "Export noctalia config to a file, and export the device-specific lockscreen widgets";
      };
    };

  flake-file.inputs.noctalia.url = "github:noctalia-dev/noctalia/cachix";

  flake-file.nixConfig = {
    extra-substituters = [ "https://noctalia.cachix.org" ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };
}
