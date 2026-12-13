{ lib, ... }:

let
  mkT3JsonMergeActivation =
    {
      lib,
      pkgs,
      fileName,
      filter,
    }:
    let
      cmp = lib.getExe' pkgs.diffutils "cmp";
      jq = lib.getExe pkgs.jq;
    in
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      merge_t3_json() {
        local t3StateDir="$HOME/.t3/userdata"
        local target="$t3StateDir/$1"
        local filter="$2"

        if [[ -v DRY_RUN ]]; then
          echo "Would update $target"
          return 0
        fi

        install -d -m 0700 "$t3StateDir"

        local tmp
        tmp="$(mktemp "$t3StateDir/.tmp.XXXXXX")"
        if [[ -s "$target" ]]; then
          if ! ${jq} -e 'type == "object"' "$target" >/dev/null 2>&1; then
            rm -f "$tmp"
            echo "warning: skipping $target because it is not a JSON object" >&2
            return 0
          fi
          if ! ${jq} "$filter" "$target" > "$tmp"; then
            rm -f "$tmp"
            echo "warning: failed to render $target" >&2
            return 0
          fi
        else
          if ! ${jq} "$filter" <<< '{}' > "$tmp"; then
            rm -f "$tmp"
            echo "warning: failed to render $target" >&2
            return 0
          fi
        fi

        if [[ -f "$target" ]] && ${cmp} -s "$tmp" "$target"; then
          rm -f "$tmp"
          return 0
        fi

        chmod 0600 "$tmp"
        mv -f "$tmp" "$target"
      }

      merge_t3_json ${lib.escapeShellArg fileName} ${lib.escapeShellArg filter}
    '';
in
{
  den.aspects.t3-code = {
    settings = {
      port = lib.mkOption {
        type = lib.types.port;
        default = 3773;
        description = "TCP port for the T3 Code server.";
      };

      allowLan = lib.mkEnableOption "exposing the T3 Code server on non-Tailscale interfaces (private networks only via --lan)";
    };

    nixos =
      {
        config,
        host,
        ...
      }:
      let
        inherit (host.settings.t3-code) port allowLan;
      in
      {
        # keep the user systemd manager running without an active login session
        users.users.${host.settings.base.primaryUser}.linger = true;

        assertions = [
          {
            assertion = config.services.tailscale.enable && config.networking.firewall.enable;
            message = "T3 Code requires Tailscale and the firewall to be enabled.";
          }
          {
            assertion = allowLan || !builtins.elem port config.networking.firewall.allowedTCPPorts;
            message = "The T3 Code port must not be opened on all interfaces unless t3-code.allowLan is enabled.";
          }
        ];

        networking.firewall =
          lib.optionalAttrs allowLan {
            allowedTCPPorts = [ port ];
          }
          // lib.optionalAttrs (!allowLan) {
            interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
              port
            ];
          };
      };

    homeManager =
      {
        host,
        inputs',
        lib,
        pkgs,
        ...
      }:
      let
        inherit (host.settings.t3-code) port;
        llmAgentsPackages = inputs'.llm-agents.packages;
      in
      {
        home.packages = [
          llmAgentsPackages.t3code
          pkgs.cloudflared # t3 connect uses cloudflared as its relay client
        ];

        systemd.user.services.t3code = {
          Unit = {
            Description = "T3 Code server";
            After = [ "network.target" ];
            StartLimitIntervalSec = 300;
            StartLimitBurst = 5;
          };

          Service = {
            Type = "simple";
            WorkingDirectory = "%h";
            Environment = [
              "T3CODE_HOME=%h/.t3"
              # use the disk-backed key so background git fetches don't hit gpg-agent/yubikey and spam touch notifications
              ''"GIT_SSH_COMMAND=ssh -i %h/.ssh/id_ed25519 -o IdentitiesOnly=yes -o IdentityAgent=none"''
            ];
            EnvironmentFile = "-%h/.t3/service.env";
            # --lan binds 0.0.0.0 with private-network filtering so T3 Connect can resolve a loopback origin while the firewall controls which interfaces accept remote connections
            ExecStart = "${lib.getExe llmAgentsPackages.t3code} serve --lan --port ${toString port}";
            # allow graceful shutdown before systemd signals remaining helpers
            KillMode = "mixed";
            # agent helpers share the cgroup and must not take down the server if OOM-killed
            OOMPolicy = "continue";
            Restart = "always";
            RestartSec = 5;
            OOMScoreAdjust = 100;
          };

          Install.WantedBy = [ "default.target" ];
        };

        # merge minimal compatibility defaults while leaving UI and server settings writable
        home.activation.configureT3Code = mkT3JsonMergeActivation {
          inherit lib pkgs;
          fileName = "settings.json";
          filter = ''if has("linkedEnvironmentsEnabled") then . else . + { linkedEnvironmentsEnabled: true } end'';
        };
      };

    provides.for-workstation.homeManager =
      {
        config,
        inputs',
        lib,
        pkgs,
        ...
      }:
      {
        home.packages = [
          inputs'.llm-agents.packages.t3code-desktop
        ];

        # desktop's built-in server conflicts with t3code.service on server-owner.sqlite
        home.activation.configureT3CodeDesktop =
          lib.mkIf (config.systemd.user.services ? t3code)
            (mkT3JsonMergeActivation {
              inherit lib pkgs;
              fileName = "desktop-settings.json";
              filter = ". + { localEnvironmentEnabled: false }";
            });
      };
  };
}
