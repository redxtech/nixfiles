{ self, inputs, ... }:

{
  den.aspects.hermes = {
    nixos = { host, config, ... }: {
      network.services.hermes =
        config.home-manager.users.${host.settings.base.primaryUser}.services.hermes-agent.webapp.port;

      # enable accessibility service for hermes computer_use skill
      services.gnome.at-spi2-core.enable = true;
      systemd.user.services.at-spi-dbus-bus.wantedBy = [ "graphical-session.target" ];
    };

    homeManager =
      {
        self',
        inputs',
        config,
        osConfig,
        pkgs,
        lib,
        ...
      }:
      let
        llmAgentsPackages = inputs'.llm-agents.packages;
        selfPackages = self'.packages;
        hermesPythonPackages = config.services.hermes-agent.package.python.pkgs;
        honchoSource = pkgs.fetchFromGitHub {
          owner = "plastic-labs";
          repo = "honcho";
          rev = "f014a64306bac21f233f51a8e5cddf94a704f62d";
          hash = "sha256-zZhrst/o66Yo9Z1iHMQkBxtrDLn5haC2uh5nSMcBz8I=";
        };
        honchoPlugin = pkgs.runCommand "honcho-1.0.0" { } ''
          ln -s ${honchoSource}/hermes-plugin-honcho "$out"
        '';
        officialPluginsSource = pkgs.fetchFromGitHub {
          owner = "NousResearch";
          repo = "hermes-official-plugins";
          rev = "4ddf7c2c7ed6d4664e7c17b24f17c20e94225116";
          hash = "sha256-PkS58HC1SPlC6RnNOhkLNt5Du+HwXV3eJtLgd57tR6U=";
        };
        googlePlugin = pkgs.runCommand "google-1.1.1" { } ''
          ln -s ${officialPluginsSource}/google "$out"
        '';
        honchoSdk = hermesPythonPackages.buildPythonPackage {
          pname = "honcho-ai";
          version = "2.5.0";
          src = "${honchoSource}/sdks/python";
          pyproject = true;
          build-system = [
            hermesPythonPackages.setuptools
            hermesPythonPackages.wheel
          ];
          # the sealed hermes venv owns these distributions at compatible locked versions
          buildInputs = [
            hermesPythonPackages.httpx
            hermesPythonPackages.pydantic
          ];
          pythonImportsCheck = [ "honcho" ];
        };
      in
      {
        imports = [ self.homeManagerModules.hermes ];

        services.hermes-agent = {
          enable = true;
          # upstream's header-overlap patch targets newer patchelf, not nixpkgs' 0.15.2,
          # and upstream packages.nix omits version so install-stamp.json defaults to 0.0.0
          package = inputs'.hermes-agent.packages.default.override (
            previous:
            lib.optionalAttrs (lib.versionOlder pkgs.patchelf.version "0.18") {
              pmPackages = lib.mapAttrs (
                _: package:
                package.overrideAttrs (old: {
                  nativeBuildInputs = map (
                    input: if (input.pname or "") == "patchelf" then pkgs.patchelf else input
                  ) old.nativeBuildInputs;
                })
              ) previous.pmPackages;
            }
            // lib.optionalAttrs ((previous.version or "0.0.0") == "0.0.0") {
              version =
                (builtins.fromTOML (builtins.readFile "${inputs.hermes-agent}/pyproject.toml")).project.version;
            }
          );
          workingDirectory = "${config.home.homeDirectory}/Documents/personal";
          extraArgs = [
            "run"
            "--replace"
            "--external-supervisor"
          ];

          webapp = {
            enable = true;
            publicUrl = "https://hermes.${osConfig.networking.fqdn}";
          };
          gateway.port = 8642;

          documents."AGENTS.md" = ../agents/AGENTS.md;

          managedSettings = {
            plugins.enabled = [
              "hermes-lcm"
              "rtk-rewrite"
            ];

            mcp_servers = {
              codebase-memory.command = lib.getExe selfPackages.codebase-memory-mcp;
              nixos.command = lib.getExe pkgs.mcp-nixos;
              super-productivity.command = lib.getExe self'.packages.super-productivity-mcp;
              fastmail = {
                url = "https://api.fastmail.com/mcp";
                headers.Authorization = "Bearer \${MCP_FASTMAIL_KEY}";
                timeout = 180;
              };
              strava.command = lib.getExe self'.packages.strava-mcp;
              liftosaur = {
                url = "https://www.liftosaur.com/mcp";
                headers.Authorization = "Bearer \${MCP_LIFTOSAUR_KEY}";
                timeout = 180;
              };
              kagi = {
                url = "https://mcp.kagi.com/mcp";
                headers.Authorization = "Bearer \${MCP_KAGI_KEY}";
                timeout = 180;
              };
              karakeep = {
                command = lib.getExe self'.packages.karakeep-mcp;
                env = {
                  KARAKEEP_API_ADDR = "https://karakeep.super.fish";
                  KARAKEEP_API_KEY = "\${MCP_KARAKEEP_KEY}";
                };
              };
            };
          };

          environmentFiles = [ config.sops.secrets."hermes.env".path ];
          environment.CUA_DRIVER_RS_ENABLE_WAYLAND = "1";

          extraPackages = [
            pkgs.defuddle
            pkgs.ffmpeg-full
            pkgs.home-assistant-cli
            pkgs.jq
            pkgs.mcp-nixos
            pkgs.obsidian
            selfPackages.codebase-memory-mcp
            selfPackages.cyber-mux
            selfPackages.docker-axi
            selfPackages.gh-axi
            selfPackages.gws-axi
            selfPackages.kagi-mcp
            selfPackages.karakeep-cli
            selfPackages.kubernetes-axi
            selfPackages.mcp-remote
            selfPackages.strava-mcp
            selfPackages.super-productivity-mcp
            llmAgentsPackages.rtk
          ];

          extraLibraries = [ pkgs.portaudio ];

          extraPlugins = [
            (pkgs.fetchFromGitHub {
              owner = "stephenschoettler";
              repo = "hermes-lcm";
              rev = "v0.20.0";
              hash = "sha256-yJ1Nn+su7YbKd+cgVOizXChzLbKHqTprSprF1p9/HYk=";
            })
            honchoPlugin
            googlePlugin
          ];

          extraPythonPackages = [
            honchoSdk
            (
              let
                pname = "rtk-hermes";
                version = "1.2.3";
              in
              hermesPythonPackages.buildPythonPackage {
                inherit pname version;
                src = pkgs.fetchFromGitHub {
                  owner = "ogallotti";
                  repo = pname;
                  rev = "v${version}";
                  hash = "sha256-7YRW6PODrCapfYLFn3DvgHAEME//RGC48GQt+s9ot0s=";
                };
                format = "pyproject";
                build-system = [ hermesPythonPackages.setuptools ];
              }
            )
          ];

          extraDependencyGroups = [
            "messaging"
            "edge-tts"
            "exa"
            "voice"
            "tts-premium"
          ];
        };

        home.packages = [ config.services.hermes-agent.desktopPackage ];

        sops.secrets."hermes.env".sopsFile = ../../../../secrets/users/gabe/hermes.yaml;
      };
  };

  flake-file.inputs.hermes-agent = {
    url = "github:NousResearch/hermes-agent";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
