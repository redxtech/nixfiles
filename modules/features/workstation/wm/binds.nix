{
  den.aspects.window-manager-binds.homeManager =
    {
      self',
      host,
      config,
      pkgs,
      lib,
      ...
    }:
    {
      programs.umbriel.settings.keybinds =
        let
          noctalia = cmd: "spawn noctalia msg ${cmd}";
        in
        lib.mkMerge [
          # launchers
          (
            let
              foot = config.programs.foot.package;
              kitty = lib.getExe config.programs.kitty.package;
            in
            {
              "Mod+Return" = "spawn ${lib.getExe' foot "footclient"}";
              "Mod+Ctrl+Return" = "spawn ${kitty} --single-instance";
              # give the compositor a new process to associate with its floating launch token
              "Mod+Shift+Return" = "spawn-floating ${lib.getExe foot}";
              "Mod+Ctrl+Shift+Return" = "spawn-floating ${kitty}";

              "Mod+W" = "spawn ${lib.getExe config.programs.firefox.package}";
              "Mod+G" =
                "spawn ${lib.getExe' pkgs.xdg-utils "xdg-open"} ${lib.escapeShellArg config.home.homeDirectory}";
              "Mod+N" = "spawn ${
                lib.escapeShellArgs [
                  (lib.getExe config.programs.obsidian.package)
                  "eval"
                  "code=const win=require('electron').remote.getCurrentWindow(); win.isMinimized() ? win.restore() : win.show(); win.focus()"
                ]
              }";

              "Mod+Space" = "spawn ${lib.getExe config.programs.fuzzel.package}";
              "Mod+Shift+Space" = noctalia "panel-toggle launcher";
              "Mod+C" = noctalia "panel-toggle clipboard";
              "Mod+Ctrl+L" = noctalia "session lock";

              # TODO: add Mod+M for ndrop btop and Mod+Shift+W for choosing a wallpaper
            }
          )

          # system
          {
            "Mod+Backspace" = "spawn ${lib.getExe config.scripts.scripts.powermenu}";
            "Mod+Shift+Backspace" = noctalia "panel-toggle session";
            "Mod+Shift+E" = {
              action = "session-quit";
              repeat = false;
            };
            "Mod+Shift+P" = "dpms-off";
            "Mod+Shift+Slash" = "cheatsheet-open";
          }

          # window manipulation
          {
            "Mod+Q" = {
              action = "window-close";
              repeat = false;
            };
            "Mod+F" = "window-toggle-fullscreen";
            # "Mod+Shift+F" = "window-toggle-windowed-fullscreen"; # TODO: enable when pr is merged (https://github.com/noctalia-dev/umbriel/pull/936)
            "Mod+M" = "window-toggle-maximize";
            "Mod+Shift+M" = "window-toggle-maximize-to-edges";
            "Mod+R" = "window-cycle-primary-extent";
            "Mod+Shift+R" = "window-cycle-secondary-extent";

            "Mod+S" = "window-toggle-floating";
            "Mod+T" = "column-toggle-tabbed";
            "Mod+Comma" = "window-consume-or-expel-left";
            "Mod+Period" = "window-consume-or-expel-right";
            "Mod+Y" = "window-toggle-pinned";

            "Mod+grave" = {
              action = "overview-toggle";
              repeat = false;
            };

            "Mod+Minus" = "window-modify-primary-extent -0.1";
            "Mod+Equal" = "window-modify-primary-extent +0.1";
            "Mod+Shift+Minus" = "window-modify-secondary-extent -0.1";
            "Mod+Shift+Equal" = "window-modify-secondary-extent +0.1";
          }

          # navigation
          {
            "Mod+H" = "window-focus-or-output-left";
            "Mod+J" = "window-focus-or-workspace-down";
            "Mod+K" = "window-focus-or-workspace-up";
            "Mod+L" = "window-focus-or-output-right";
            "Mod+Left" = "window-focus-left";
            "Mod+Down" = "window-focus-down";
            "Mod+Up" = "window-focus-up";
            "Mod+Right" = "window-focus-right";

            "Mod+Alt+H" = "column-focus-tab-previous";
            "Mod+Alt+J" = "column-focus-tab-next";
            "Mod+Alt+K" = "column-focus-tab-previous";
            "Mod+Alt+L" = "column-focus-tab-next";

            "Mod+Shift+H" = "window-swap-left";
            "Mod+Shift+J" = "window-move-or-workspace-down";
            "Mod+Shift+K" = "window-move-or-workspace-up";
            "Mod+Shift+L" = "window-swap-right";
            "Mod+Shift+Left" = "column-move-left";
            "Mod+Shift+Down" = "window-move-down";
            "Mod+Shift+Up" = "window-move-up";
            "Mod+Shift+Right" = "column-move-right";

            "Mod+Home" = "column-focus-first";
            "Mod+End" = "column-focus-last";
            "Mod+Shift+Home" = "column-move-to-first";
            "Mod+Shift+End" = "column-move-to-last";

            "Mod+O" = "output-focus-next";
            "Mod+Shift+O" = "window-move-to-output-next";
            "Mod+Ctrl+Left" = "output-focus-left";
            "Mod+Ctrl+Down" = "output-focus-down";
            "Mod+Ctrl+Up" = "output-focus-up";
            "Mod+Ctrl+Right" = "output-focus-right";

            "Mod+Ctrl+Shift+Left" = "column-move-to-output-left";
            "Mod+Ctrl+Shift+Down" = "column-move-to-output-down";
            "Mod+Ctrl+Shift+Up" = "column-move-to-output-up";
            "Mod+Ctrl+Shift+Right" = "column-move-to-output-right";

            "Mod+WheelDown" = {
              action = "workspace-next";
              cooldown_ms = 150;
            };
            "Mod+WheelUp" = {
              action = "workspace-previous";
              cooldown_ms = 150;
            };
            "Mod+Ctrl+WheelDown" = {
              action = "column-move-to-workspace-next";
              cooldown_ms = 150;
            };
            "Mod+Ctrl+WheelUp" = {
              action = "column-move-to-workspace-previous";
              cooldown_ms = 150;
            };
            "Mod+WheelRight" = "window-focus-right";
            "Mod+WheelLeft" = "window-focus-left";
            "Mod+Ctrl+WheelRight" = "column-move-right";
            "Mod+Ctrl+WheelLeft" = "column-move-left";
          }

          # names keep the same destinations across outputs
          (
            let
              key = number: toString (lib.mod number 10);
              workspaces = lib.concatMap (monitor: monitor.workspaces) host.settings.monitors.monitors;
            in
            builtins.listToAttrs (
              lib.concatMap (workspace: [
                {
                  name = "Mod+${key workspace.number}";
                  value = "workspace-switch --name ${lib.escapeShellArg workspace.name}";
                }
                {
                  name = "Mod+Shift+${key workspace.number}";
                  value = "window-move-to-workspace-silent --name ${lib.escapeShellArg workspace.name}";
                }
              ]) workspaces
            )
          )

          # screenshots
          (
            let
              directory = lib.escapeShellArg "${config.xdg.userDirs.pictures}/screenshots";
              path = "${directory}/$(date +%Y/%Y-%m-%d_%H-%M-%S).png";
              preparePath = "spawn file=${path} && mkdir -p \"\${file%/*}\"";
              wayshot = lib.getExe pkgs.wayshot;
              capture = options: "${preparePath} && ${wayshot} --clipboard \"$file\" ${options} > /dev/null";
              # bypass the clipboard setting so the stream closes after capture
              annotate =
                options:
                "${preparePath} && ${wayshot} --config /dev/null --silent --cursor - ${options} | ${lib.getExe pkgs.satty} -f - --output-filename \"$file\"";
              primary = lib.head (lib.filter (m: m.primary) host.settings.monitors.monitors);
              primaryOutput = "--output ${lib.escapeShellArg primary.name}";
              captureOptions = "--save-to-file --copy-to-clipboard --no-annotate --no-pipe-to-command --no-append-mode-suffix --directory ${directory} --filename-pattern '%Y/%Y-%m-%d_%H-%M-%S' --format png";
            in
            {
              "Print" = capture "--geometry"; # default screenshot: select area
              "Mod+Print" = annotate "--geometry"; # select area + modify result
              "Shift+Print" = capture primaryOutput; # capture main monitor
              "Mod+Shift+Print" = annotate primaryOutput; # capture main monitor + modify result
              "Ctrl+Print" = noctalia "screenshot-fullscreen ${captureOptions} --show-cursor"; # capture current monitor
              "Alt+Print" = noctalia "screenshot-window ${captureOptions} --no-show-cursor"; # capture current window
            }
          )

          # voice control
          (
            let
              vox = lib.getExe self'.packages.voxtype-full;
            in
            {
              "Mod+V" = "spawn ${vox} record toggle";
              "Mod+Shift+V" = "spawn ${vox} record stop";
            }
          )

          # media
          (
            let
              playerctl = player: action: {
                action = "spawn ${lib.getExe pkgs.playerctl}${
                  lib.optionalString (player != null) " --player=${lib.escapeShellArg player}"
                } ${action}";
                allow_when_locked = true;
              };
            in
            {
              "XF86AudioPlay" = playerctl "spotifast" "play-pause";
              "XF86AudioNext" = playerctl "spotifast" "next";
              "XF86AudioPrev" = playerctl "spotifast" "previous";

              "Shift+XF86AudioPlay" = playerctl "firefox" "play-pause";
              "Shift+XF86AudioNext" = playerctl "firefox" "next";
              "Shift+XF86AudioPrev" = playerctl "firefox" "previous";

              "Alt+XF86AudioPlay" = playerctl "mpv" "play-pause";
              "Alt+XF86AudioNext" = playerctl "mpv" "next";
              "Alt+XF86AudioPrev" = playerctl "mpv" "previous";

              "Ctrl+XF86AudioPlay" = playerctl null "play-pause";
              "Ctrl+XF86AudioNext" = playerctl null "next";
              "Ctrl+XF86AudioPrev" = playerctl null "previous";

              "XF86AudioRaiseVolume" = noctalia "volume-up";
              "XF86AudioLowerVolume" = noctalia "volume-down";
              "XF86AudioMute" = noctalia "volume-mute";
              "XF86AudioMicMute" = noctalia "mic-mute";
              "XF86MonBrightnessUp" = noctalia "brightness-up";
              "XF86MonBrightnessDown" = noctalia "brightness-down";
            }
          )
        ];
    };
}
