{ self, ... }:

{
  den.aspects.tautulli.nixos =
    {
      config,
      host,
      lib,
      ...
    }:
    let
      server = host.settings.server;
      port = 8181;
      inherit (self.lib.containers) mkPorts;
      inherit (self.lib.containers.labels.traefik config.networking.fqdn) mkAllLabels;
    in
    {
      virtualisation.oci-containers.containers.tautulli = {
        image = "lscr.io/linuxserver/tautulli:latest";
        labels = mkAllLabels "tautulli" port {
          name = "tautulli";
          group = "monitoring";
          icon = "tautulli.svg";
          href = "https://tautulli.${config.networking.fqdn}";
          desc = "plex stats page";
        };
        environment = self.lib.server.defaultEnvironment {
          uid = server.uid;
          gid = server.gid;
          timeZone = config.time.timeZone;
        };
        ports = [ (mkPorts port) ];
        volumes = [
          ((self.lib.server.volumes server).config "tautulli")
          "${server.configRoot}/plex/Plex Media Server/Logs:/Logs"
        ];
      };

      systemd.services.docker-tautulli.serviceConfig = {
        # watchtower can cause a clean exit when it replaces the container
        Restart = lib.mkForce "always";
        RestartSec = "15s";
      };
    };
}
