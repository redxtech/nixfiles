{ den, inputs, ... }:

{
  flake-file.inputs.umbriel.url = "github:noctalia-dev/umbriel/cachix";

  den.aspects.window-manager = {
    includes = [
      den.aspects.window-manager-binds
      den.aspects.window-manager-rules
      den.aspects.window-manager-display
    ];

    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [ inputs.umbriel.nixosModules.default ];
        programs.umbriel.enable = true;

        # the upstream launcher owns the graphical session target
        services.greetd.settings.default_session.command =
          "${lib.getExe pkgs.tuigreet} --time --remember --cmd ${lib.getExe' config.programs.umbriel.package "start-umbriel"}";

        environment.sessionVariables = {
          ELECTRON_OZONE_PLATFORM_HINT = "auto";
          NIXOS_OZONE_WL = "1";
          QT_QPA_PLATFORM = "wayland";
        };
      };

    homeManager =
      { config, lib, ... }:
      {
        imports = [ inputs.umbriel.homeModules.default ];
        programs.umbriel = {
          enable = true;
          settings = {
            general = {
              autostart = map lib.escapeShellArgs config.workstation.autostart.commands;
              focus_on_activate = true;
            };

            appearance.opaque_fullscreen = false;

            colors =
              let
                palette = config.lib.stylix.colors.withHashtag;
              in
              {
                background = palette.base00;
                backdrop = palette.base00;
                text_primary = palette.base05;
                text_muted = palette.base04;
                accent_primary = palette.base0D;
                accent_secondary = palette.base0E;
                warning = palette.base0A;
                error = palette.base08;
                border = {
                  focused = palette.base0D;
                  unfocused = palette.base03;
                };
              };

            layout = {
              gap = 10;
              mode = "scrolling";
              scrolling = {
                center_underfull_strip = false;
                default_extent_fraction = 2. / 3.;
              };
              extent_presets = [
                (1. / 3.)
                (1. / 2.)
                (2. / 3.)
                (1)
              ];
            };

            # match niri's 0.75 time scale: spring stiffness scales with inverse time squared
            animation = {
              windows_in = {
                curve = "easeoutexpo";
                duration_ms = 113;
              };
              windows_out = {
                curve = "easeoutquad";
                duration_ms = 113;
              };
              windows_move.curve = "spring:1,1422";
              windows_resize.curve = "spring:1,1422";
              workspaces.curve = "spring:1,1778";
              overview = {
                curve = "spring:1,1422";
                workspace_curve = "spring:1,1778";
              };
            };

            input = {
              focus.follows_mouse = "sloppy";
              cursor.follows_focus = false;
              window_drag_toggle = "none";
              mod_right_double_click = "none";

              keyboard = {
                options = "caps:super";
                repeat_rate = 40;
                repeat_delay = 240;
              };

              touchpad = {
                tap = true;
                disable_while_typing = true;
                natural_scroll = true;
                scroll_factor = 0.5;
                tap_button_map = "left_right_middle";
              };
            };
          };
        };
      };
  };
}
