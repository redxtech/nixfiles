{
  den.aspects.cli-config = {
    homeManager =
      {
        config,
        pkgs,
        lib,
        host,
        ...
      }:
      {
        xdg.configFile."ente/config.yaml".source =
          let
            settingsFormat = pkgs.formats.yaml { };
            settings.endpoint.api = "https://api.photos.super.fish";
          in
          settingsFormat.generate "config.yaml" settings;
      }
      // lib.optionalAttrs (host != null && host ? class) {
        sops.secrets.streamrip = {
          key = "config.toml";
          sopsFile = ../../../../secrets/users/gabe/streamrip.yaml;
          path = "${config.xdg.configHome}/streamrip/config.toml";
          mode = "0740";
        };
      };
  };
}
