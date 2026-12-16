{ self, ... }:

{
  flake.nixosModules.vibepollo =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      cfg = config.services.vibepollo;

      # Ports used are offset from a single base port, matching Sunshine/Apollo.
      generatePorts = port: offsets: map (offset: port + offset) offsets;
      defaultPort = 47989;

      appsFormat = pkgs.formats.json { };
      settingsFormat = pkgs.formats.keyValue { };

      # Deterministic UUIDv4-formatted ID per app so Vibepollo's v2 apps.json
      # keeps stable app IDs without trying to migrate/write the Nix store file.
      mkAppUuid =
        name:
        let
          h = builtins.hashString "sha256" "vibepollo-app:${name}";
        in
        "${builtins.substring 0 8 h}-${builtins.substring 8 4 h}-4${builtins.substring 13 3 h}-8${builtins.substring 17 3 h}-${builtins.substring 20 12 h}";

      appsWithUuids = map (
        app:
        {
          uuid = mkAppUuid (app.name or (builtins.toJSON app));
        }
        // app
      ) cfg.applications.apps;

      appsFile = appsFormat.generate "apps.json" (
        {
          version = 2;
          inherit (cfg.applications) env;
          apps = appsWithUuids;
        }
        // lib.optionalAttrs (cfg.applications.removed-system-apps != { }) {
          inherit (cfg.applications) removed-system-apps;
        }
      );
      configFile = settingsFormat.generate "vibepollo.conf" cfg.settings;
    in
    {
      options.services.vibepollo = {
        enable = lib.mkEnableOption "Vibepollo, a self-hosted game stream host for Moonlight";

        package = lib.mkOption {
          type = lib.types.package;
          default = self.packages.${pkgs.stdenv.hostPlatform.system}.vibepollo;
          defaultText = lib.literalExpression "self.packages.\${pkgs.stdenv.hostPlatform.system}.vibepollo";
          description = "The Vibepollo package to use.";
        };

        openFirewall = lib.mkEnableOption "opening Vibepollo's Moonlight streaming ports in the firewall";

        capSysAdmin = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Whether to give the Vibepollo binary CAP_SYS_ADMIN and CAP_SYS_NICE,
            required for DRM/KMS screen capture.
          '';
        };

        autoStart = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether Vibepollo should be started automatically.";
        };

        settings = lib.mkOption {
          default = { };
          description = ''
            Settings to be rendered into the configuration file. If this is set,
            no configuration is possible from the web UI.
          '';
          type = lib.types.submodule {
            freeformType = settingsFormat.type;
            options.port = lib.mkOption {
              type = lib.types.port;
              default = defaultPort;
              description = "Base port; other streaming ports are offset from this one.";
            };
          };
        };

        applications = lib.mkOption {
          default = { };
          description = ''
            Configuration for applications to be exposed to Moonlight. If this is set,
            no configuration is possible from the web UI.
          '';
          type = lib.types.submodule {
            options = {
              env = lib.mkOption {
                default = { };
                description = "Environment variables to be set for the applications.";
                type = lib.types.attrsOf lib.types.str;
              };
              apps = lib.mkOption {
                default = [ ];
                description = "Applications to be exposed to Moonlight.";
                type = lib.types.listOf lib.types.attrs;
              };
              removed-system-apps = lib.mkOption {
                default = { };
                description = ''
                  Built-in Vibepollo system applications to hide from Moonlight
                  (e.g. `input` for Remote Input, `monitor` for Remote Monitor).
                '';
                type = lib.types.attrsOf lib.types.attrs;
              };
            };
          };
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = !config.services.sunshine.enable;
            message = "services.vibepollo and services.sunshine cannot be enabled at the same time because they bind the same Moonlight streaming ports.";
          }
        ];

        services.vibepollo.settings.file_apps = lib.mkIf (
          cfg.applications.apps != [ ] || cfg.applications.removed-system-apps != { }
        ) "${appsFile}";

        environment.systemPackages = [ cfg.package ];

        networking.firewall = lib.mkIf cfg.openFirewall {
          allowedTCPPorts = generatePorts cfg.settings.port [
            (-5)
            0
            1
            21
          ];
          allowedUDPPorts = generatePorts cfg.settings.port [
            9
            10
            11
            13
            21
          ];
        };

        hardware.uinput.enable = true;
        boot.kernelModules = [ "uhid" ];

        services.udev.packages = [ cfg.package ];

        services.avahi = {
          enable = lib.mkDefault true;
          settings.publish = {
            disable-publishing = lib.mkDefault false;
            disable-user-service-publishing = lib.mkDefault false;
            publish-addresses = lib.mkDefault true;
          };
        };

        security.wrappers.vibepollo = lib.mkIf cfg.capSysAdmin {
          owner = "root";
          group = "root";
          capabilities = "cap_sys_admin,cap_sys_nice+p";
          source = lib.getExe cfg.package;
        };

        systemd.user.services.vibepollo = {
          description = "Vibepollo self-hosted game stream host for Moonlight";

          wantedBy = lib.mkIf cfg.autoStart [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          wants = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];

          startLimitIntervalSec = 500;
          startLimitBurst = 5;

          # Don't use default PATH so tray icon menu links open properly.
          environment.PATH = lib.mkForce null;

          serviceConfig = {
            ExecStart = utils.escapeSystemdExecArgs (
              [
                (if cfg.capSysAdmin then "${config.security.wrapperDir}/vibepollo" else "${lib.getExe cfg.package}")
              ]
              ++ lib.optionals (
                cfg.applications.apps != [ ]
                || cfg.applications.removed-system-apps != { }
                || (builtins.length (builtins.attrNames cfg.settings) > 1 || cfg.settings.port != defaultPort)
              ) [ "${configFile}" ]
            );
            Restart = "on-failure";
            RestartSec = "5s";
          };
        };
      };
    };
}
