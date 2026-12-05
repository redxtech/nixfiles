{
  den.aspects.xdg = {
    nixos =
      { pkgs, ... }:
      {
        xdg.portal = {
          xdgOpenUsePortal = true;

          # the upstream module supplies the paired capture portal and GTK
          extraPortals = [
            pkgs.xdg-desktop-portal-gnome
            pkgs.gnome-keyring
          ];

          config = {
            common = {
              default = [
                "gtk"
                "gnome"
              ];
              "org.freedesktop.impl.portal.AppChooser" = [ "gtk" ];
              "org.freedesktop.impl.portal.FileChooser" = [
                "luciole"
                "gtk"
              ];
              "org.freedesktop.impl.portal.ScreenCast" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Screenshot" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
            };

            # desktop-specific portal files replace the common file
            umbriel = {
              default = [
                "gnome"
                "gtk"
              ];
              "org.freedesktop.impl.portal.Access" = [ "gtk" ];
              "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
              "org.freedesktop.impl.portal.ScreenCast" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Screenshot" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Secret" = [
                "oo7-portal"
                "gnome-keyring"
              ];
              "org.freedesktop.impl.portal.FileChooser" = [
                "luciole"
                "gtk"
              ];
            };
          };
        };

        # for xdg-desktop-portal
        services.gnome.gnome-keyring.enable = true;
      };

    homeManager = {
      xdg = {
        enable = true;

        userDirs = {
          enable = true;
          setSessionVariables = true;
        };
      };
    };
  };
}
