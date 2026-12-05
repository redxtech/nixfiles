{
  den.aspects.window-manager-rules.homeManager =
    { config, lib, ... }:
    let
      inherit (config.lib.stylix.colors.withHashtag) base08;
      matchAppIds = ids: "^(${lib.concatMapStringsSep "|" lib.escapeRegex ids})$";
      floatingSize = {
        width = 1200;
        height = 700;
      };
    in
    {
      programs.umbriel.settings = {
        window_rule = [
          {
            match.is_dialog = false;
            blur = true;
            blur_optimized = false;
          }
          {
            match.is_dialog = true;
            default_floating = true;
          }
          {
            match.app_id = "^firefox-nightly$";
            default_focused = true;
            default_scrolling_extent = 1.0;
          }
          {
            match.app_id = matchAppIds [
              "discord"
              "vesktop"
              "equibop"
              "legcord"
              "com.discord.libdiscord"
            ];
            default_workspace = "chat";
            default_focused = false;
            focus_on_activate = false;
            default_scrolling_extent = 1.0;
          }
          {
            match.app_id = matchAppIds [
              "Element"
              "thunderbird"
              "eu.betterbird.Betterbird"
            ];
            default_workspace = "chat";
          }
          {
            match.app_id = "^spotif(y|ast)$";
            default_workspace = "music";
            default_focused = false;
            default_scrolling_extent = 1.0;
          }
          {
            match.app_id = matchAppIds [
              "foot"
              "footclient"
              "kitty"
            ];
            default_floating_size_px = floatingSize;
          }
          {
            match = {
              app_id = "^footclient$";
              xdg_tag = "^floating-terminal$";
            };
            default_floating = true;
          }
          {
            match.app_id = matchAppIds [
              "org.pulseaudio.pavucontrol"
              "pavucontrol"
              "com.saivert.pwvucontrol"
              ".piper-wrapped"
              ".blueman-manager-wrapped"
            ];
            default_floating = true;
            default_floating_size_px = floatingSize;
          }
          {
            match = {
              app_id = "^mpv$";
              title = "^Webcam$";
            };
            default_floating = true;
          }
          # generic stuff we just want to float
          {
            match.app_id = matchAppIds [
              "com.gabm.satty"
              "dev.noctalia.Noctalia"
              "dev.noctalia.UmbrielSharePicker"
            ];
            default_floating = true;
          }
          {
            # placement can retry on the first title update, not on every title change
            match = {
              app_id = "^firefox(-nightly)?$";
              title = "Extension: \\(Bitwarden Password Manager\\)";
            };
            default_floating = true;
            default_floating_size_px = {
              width = 650;
              height = 725;
            };
            default_position = {
              anchor = "center";
              x = 0;
              y = 0;
            };
          }
          {
            match.title = "^Picture.in.Picture$";
            default_pinned = true;
          }
          {
            match.is_cast_target = true;
            border_width = 5;
            border_color_focused = base08;
            border_color_unfocused = base08;
          }
          {
            match = {
              app_id = matchAppIds [
                "nemo"
                "thunar"
                "nautilus"
                "dolphin"
              ];
              is_focused = false;
            };
            opacity = 0.9;
          }
          {
            match.app_id = "^gamescope$";
            default_fullscreen = true;
          }
          {
            match = {
              app_id = "^steam$";
              title = "^notificationtoasts_[0-9]+_desktop$";
            };
            default_floating = true;
            default_focused = false;
            default_position = {
              anchor = "bottom_right";
              x = 10;
              y = 10;
            };
          }
        ];
      };
    };
}
