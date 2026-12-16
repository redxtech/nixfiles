{
  den,
  self,
  lib,
  ...
}:

let
  capitalize =
    str:
    let
      charsRaw = lib.splitString "" str;
      chars = lib.tail charsRaw; # drop the empty string at the start
      firstChar = lib.toUpper (lib.head chars);
      restChars = lib.tail chars;
    in
    firstChar + lib.concatStrings restChars;

  mkMoonlightHostConfig =
    {
      config,
      host,
      pkgs,
    }:
    let
      inherit (host.settings.monitors) monitors;
      primaryMonitor = (lib.head (lib.filter (m: m.primary) monitors)).name;
      monitorIndex = lib.lists.findFirstIndex (x: x.name == primaryMonitor) 0 monitors;
      umbrielEnabled = config.programs.umbriel.enable or false;
      streamRuntimeInputs = [
        config.programs.umbriel.package
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.iproute2
        pkgs.jq
        pkgs.systemd
      ];
      streamUp = pkgs.writeShellApplication {
        name = "stream-up";
        runtimeInputs = streamRuntimeInputs;
        text = builtins.readFile ./stream-up.sh;
      };
      streamDown = pkgs.writeShellApplication {
        name = "stream-down";
        runtimeInputs = [
          config.programs.umbriel.package
          pkgs.systemd
        ];
        text = builtins.readFile ./stream-down.sh;
      };
    in
    {
      enable = lib.mkDefault true;
      autoStart = true;
      openFirewall = true;
      capSysAdmin = true;

      settings = {
        sunshine_name = capitalize config.networking.hostName;
        output_name = if umbrielEnabled then primaryMonitor else monitorIndex;
      }
      // lib.optionalAttrs umbrielEnabled {
        # kms avoids wlgrab's implicit-modifier GBM allocation, which breaks PyroWave
        capture = "kms";
        global_prep_cmd = builtins.toJSON [
          {
            do = "${lib.getExe streamUp} ${primaryMonitor}";
            undo = "${lib.getExe streamDown} ${primaryMonitor}";
          }
        ];
      };

      applications.apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
        }
        {
          name = "Steam Big Picture";
          output = "steam.txt";
          detached = [
            "${lib.getExe' pkgs.util-linux "setsid"} ${lib.getExe pkgs.steam} steam://open/bigpicture"
          ];
          prep-cmd = [
            {
              do = "";
              undo = "${lib.getExe pkgs.steam} steam://close/bigpicture";
            }
          ];
          image-path = "steam.png";
        }
        (lib.mkIf config.services.moondeck-buddy.enable {
          name = "MoonDeckStream";
          cmd = lib.getExe' config.services.moondeck-buddy.package "MoonDeckStream";
          image-path = "steam.png";
          auto-detach = false;
          wait-all = false;
        })
      ];
    };

  mkMoonlightProvider =
    {
      service,
      imports ? [ ],
      extraConfig ? { },
    }:
    {
      nixos =
        {
          host,
          config,
          pkgs,
          ...
        }:
        let
          webUiPort = (config.services.${service}.settings.port or 47989) + 1;
        in
        {
          inherit imports;

          services.${service} = lib.mkMerge [
            (mkMoonlightHostConfig {
              inherit
                host
                config
                pkgs
                ;
            })
            extraConfig
          ];

          services.traefik.dynamicConfigOptions.http = lib.mkIf config.services.${service}.enable {
            services.shine.loadBalancer = {
              servers = [ { url = "https://127.0.0.1:${toString webUiPort}"; } ];
              serversTransport = "ignorecert";
            };
            routers.shine = {
              rule = "Host(`shine.${config.networking.fqdn}`)";
              service = "shine";
              entrypoints = [ "websecure" ];
            };
          };
        };
    };
in
{
  # NOTE: needs to be enabled per-host
  den.aspects.streaming = {
    settings.moondeck = lib.mkEnableOption "Enable moondeck-buddy." // {
      default = true;
    };

    includes = [
      # den.aspects.streaming._.sunshine
      den.aspects.streaming._.vibepollo
    ];

    nixos =
      { host, config, ... }:
      let
        vibepolloEnabled = config.services.vibepollo.enable or false;
        sunshineEnabled = config.services.sunshine.enable;
      in
      {
        imports = [ self.nixosModules.moondeck-buddy ];

        assertions = lib.optionals sunshineEnabled [
          {
            assertion = !vibepolloEnabled;
            message = "services.sunshine and services.vibepollo cannot be enabled at the same time because they bind the same Moonlight streaming ports.";
          }
        ];

        services.moondeck-buddy = {
          enable = (sunshineEnabled || vibepolloEnabled) && host.settings.streaming.moondeck;
          openFirewall = true;
        };
      };

    provides = {
      sunshine = mkMoonlightProvider { service = "sunshine"; };
      vibepollo = mkMoonlightProvider {
        service = "vibepollo";
        imports = [ self.nixosModules.vibepollo ];
        extraConfig = {
          # map home (windows vk 0x24) to the host virtual gamepad guide button so
          # steam deck clients can open host steam overlay via a steam input chord
          settings.guide_button_key = 36;
          # hide vibepollo's built-in remote input and remote monitor entries
          applications.removed-system-apps = {
            input = { };
            monitor = { };
          };
        };
      };
    };
  };
}
