{
  perSystem =
    {
      pkgs,
      lib,
      self',
      ...
    }:
    {
      packages.sunbird =
        let
          phoenix = self'.packages.discord-phoenix;
          pins = lib.importJSON ../discord-phoenix/pins.json;
        in
        pkgs.appimageTools.wrapAppImage (finalAttrs: {
          pname = "sunbird";
          inherit (pins.sunbird) version;

          src = pkgs.fetchurl {
            inherit (pins.sunbird) url hash;
          };

          # reuse the extraction so both launchers run the same Phoenix build
          inherit (phoenix) contents;
          passthru = { inherit (phoenix) updateScript; };

          extraBwrapArgs = [
            # keep the loader out of host-side helpers
            ''--setenv LD_PRELOAD "${finalAttrs.src}"''
            # route discord:// links back through sunbird
            ''--setenv APPIMAGE "$0"''
          ];

          nativeBuildInputs = [ pkgs.desktop-file-utils ];

          extraInstallCommands = ''
            desktop="$out/share/applications/${finalAttrs.pname}.desktop"
            install -Dm644 ${finalAttrs.contents}/usr/share/applications/com.discord.libdiscord.desktop "$desktop"
            desktop-file-edit \
              --set-name=Sunbird \
              --set-comment="Discord Phoenix with Sunbird plugins" \
              --set-key=Exec --set-value="$out/bin/${finalAttrs.pname} %u" \
              --add-mime-type=x-scheme-handler/discord \
              "$desktop"

            if [[ -d ${finalAttrs.contents}/usr/share/icons ]]; then
              cp -r ${finalAttrs.contents}/usr/share/icons "$out/share/"
            fi
          '';

          meta = {
            description = "Plugin runtime for Discord Phoenix";
            homepage = "https://sunbird.tools/";
            license = [
              lib.licenses.eupl12
              phoenix.meta.license
            ];
            mainProgram = "sunbird";
            platforms = [ "x86_64-linux" ];
          };
        });
    };
}
