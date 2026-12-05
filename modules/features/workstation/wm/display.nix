{
  den.aspects.window-manager-display.homeManager =
    { host, lib, ... }:
    let
      inherit (host.settings.monitors) monitors;
      primary = lib.findFirst (monitor: monitor.primary) null monitors;
    in
    {
      programs.umbriel.settings = {
        general = lib.optionalAttrs (primary != null) { xwayland_primary_output = primary.name; };

        output = lib.listToAttrs (
          map (
            monitor:
            lib.nameValuePair monitor.name {
              enabled = monitor.enable;
              focus_at_startup = monitor.primary;
              mode = "${toString monitor.width}x${toString monitor.height}@${builtins.toJSON monitor.rate}";
              position = [
                monitor.x
                monitor.y
              ];
              inherit (monitor) scale;
              hdr = "auto";
            }
          ) monitors
        );

        # named rules persist alongside the native dynamic workspace inventory
        workspace = lib.concatMap (
          monitor:
          map (workspace: {
            inherit (workspace) name;
            output = monitor.name;
          }) (lib.sortOn (workspace: workspace.number) monitor.workspaces)
        ) monitors;
      };
    };
}
