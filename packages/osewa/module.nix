{ self, ... }:

{
  flake.nixosModules.osewa =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.osewa;
      port = 7322;
      account = config.users.users.${cfg.user};
    in
    {
      options.services.osewa = {
        enable = lib.mkEnableOption "Osewa server";

        package = lib.mkOption {
          type = lib.types.package;
          default = self.packages.${pkgs.stdenv.hostPlatform.system}.osewa;
          defaultText = lib.literalExpression "inputs.nixfiles.packages.\${pkgs.stdenv.hostPlatform.system}.osewa";
          description = "The Osewa package to use.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          description = "The normal user whose remote sessions Osewa serves.";
        };

        openFirewall = lib.mkEnableOption "opening Osewa's TCP and UDP port";
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = account.isNormalUser && account.uid != 0;
            message = "services.osewa.user must name a normal user with a non-root UID.";
          }
        ];

        environment.systemPackages = [ cfg.package ];
        users.users.${cfg.user}.linger = true;

        networking.firewall = lib.mkIf cfg.openFirewall {
          allowedTCPPorts = [ port ];
          allowedUDPPorts = [ port ];
        };

        systemd.user.services.osewa = {
          description = "Osewa server";
          wantedBy = [ "default.target" ];
          unitConfig.ConditionUser = cfg.user;
          environment.OSEWA_AUTO_UPDATE = "off";

          serviceConfig = {
            ExecStart = "${lib.getExe cfg.package} server --listen :${toString port}";
            WorkingDirectory = "%h";
            # keep terminal holders alive when systemd restarts the listener
            KillMode = "process";
            Restart = "on-failure";
            RestartSec = 2;
          };
        };
      };
    };
}
