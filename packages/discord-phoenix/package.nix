{
  perSystem =
    {
      pkgs,
      lib,
      packageUpdateScripts,
      ...
    }:
    let
      pins = lib.importJSON ./pins.json;

      fallbackDesktopItem = pkgs.makeDesktopItem {
        name = "com.discord.libdiscord";
        desktopName = "Discord Phoenix";
        exec = "discord-phoenix %u";
        icon = "applications-internet";
        categories = [
          "Network"
          "InstantMessaging"
        ];
        startupWMClass = "com.discord.libdiscord";
      };

      updateScript = lib.getExe (
        packageUpdateScripts.nodeScript {
          packageName = "discord-phoenix-and-sunbird";
          script = ./update.mjs;
          args = [ "packages/discord-phoenix" ];
          runtimeInputs = [ pkgs.nix ];
        }
      );
    in
    {
      packages.discord-phoenix = pkgs.appimageTools.wrapAppImage (finalAttrs: {
        pname = "discord-phoenix";
        inherit (pins.discord-phoenix) version;

        src = pkgs.fetchurl {
          inherit (pins.discord-phoenix) url hash;
        };

        # keep the existing FHS runtime with the Discord archive instead of the AppImage
        contents =
          pkgs.runCommand "${finalAttrs.pname}-${finalAttrs.version}-extracted"
            {
              nativeBuildInputs = [ pkgs.brotli ];
            }
            ''
              mkdir -p "$out/usr"
              brotli -dc ${finalAttrs.src} | tar -x -C "$out/usr" --strip-components=1 files

              desktop="$out/usr/share/applications/com.discord.libdiscord.desktop"
              if [[ ! -f "$desktop" ]]; then
                install -Dm644 ${fallbackDesktopItem}/share/applications/com.discord.libdiscord.desktop "$desktop"
              fi

              for executable in discord-phoenix DiscordDevelopment; do
                if [[ -x "$out/usr/bin/$executable" ]]; then
                  printf '#!/bin/sh\nexec "$APPDIR/usr/bin/%s" "$@"\n' "$executable" > "$out/AppRun"
                  chmod +x "$out/AppRun"
                  exit 0
                fi
              done
              echo "The Discord archive has no Phoenix executable." >&2
              exit 1
            '';

        passthru = {
          inherit (finalAttrs) contents;
          inherit updateScript;
        };

        nativeBuildInputs = [
          pkgs.desktop-file-utils
          pkgs.makeWrapper
        ];

        extraInstallCommands = ''
          launcher="$out/bin/${finalAttrs.pname}"
          # phoenix uses APPIMAGE to register its launcher for discord:// links
          wrapProgram "$launcher" --set APPIMAGE "$launcher"

          desktop="$out/share/applications/com.discord.libdiscord.desktop"
          install -Dm644 ${finalAttrs.contents}/usr/share/applications/com.discord.libdiscord.desktop "$desktop"
          desktop-file-edit \
            --set-key=Exec --set-value="$launcher %u" \
            --add-mime-type=x-scheme-handler/discord \
            "$desktop"

          if [[ -d ${finalAttrs.contents}/usr/share/icons ]]; then
            cp -r ${finalAttrs.contents}/usr/share/icons "$out/share/"
          fi
        '';

        meta = {
          description = "Native Discord alpha client";
          homepage = "https://discord.com/";
          license = lib.licenses.unfree;
          mainProgram = "discord-phoenix";
          platforms = [ "x86_64-linux" ];
        };
      });
    };
}
