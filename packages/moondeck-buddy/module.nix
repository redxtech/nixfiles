{ self, ... }:

{
  flake.nixosModules.moondeck-buddy =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.moondeck-buddy;
      targetUnit = if cfg.streamingUnit != null then cfg.streamingUnit else "graphical-session.target";
    in
    {
      options.services.moondeck-buddy = {
        enable = lib.mkEnableOption "MoonDeckBuddy, a companion helper for Moonlight and Steam Deck";

        package = lib.mkOption {
          type = lib.types.package;
          default = self.packages.${pkgs.stdenv.hostPlatform.system}.moondeck-buddy;
          defaultText = lib.literalExpression "self.packages.\${pkgs.stdenv.hostPlatform.system}.moondeck-buddy";
          description = "The MoonDeckBuddy package to use.";
        };

        streamingUnit = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default =
            if config.services.vibepollo.enable or false then
              "vibepollo.service"
            else if config.services.sunshine.enable then
              "sunshine.service"
            else
              null;
          defaultText = lib.literalExpression ''
            if config.services.vibepollo.enable or false then
              "vibepollo.service"
            else if config.services.sunshine.enable then
              "sunshine.service"
            else
              null
          '';
          example = "sunshine.service";
          description = ''
            User systemd unit that MoonDeckBuddy follows (`After`, `PartOf`, and
            `WantedBy`). When `null`, MoonDeckBuddy starts with
            `graphical-session.target`.
          '';
        };

        openFirewall = lib.mkEnableOption "opening MoonDeckBuddy's TCP port in the firewall";
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [ cfg.package ];

        networking.firewall = lib.mkIf cfg.openFirewall {
          allowedTCPPorts = [ 59999 ];
        };

        systemd.user.services.moondeck-buddy = {
          description = "MoonDeckBuddy";
          after = [ targetUnit ];
          partOf = [ targetUnit ];
          wantedBy = [ targetUnit ];

          # MoonDeckBuddy runs `which steam` to locate and invoke Steam.
          path = [
            pkgs.which
          ]
          ++ lib.optional config.programs.steam.enable config.programs.steam.package;

          serviceConfig = {
            ExecStart = lib.getExe cfg.package;
            Restart = "on-failure";
          };
        };
      };
    };
}
