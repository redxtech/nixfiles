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
        in
        pkgs.appimageTools.wrapAppImage (finalAttrs: {
          pname = "sunbird";
          # match the loader build listed at https://assets.sunbird.tools/version.json
          version = "2026.12.04.0009-2dfc98a";

          src = pkgs.fetchurl {
            url = "https://assets.sunbird.tools/plugins/libphoenix-linux-x86_64.so";
            hash = "sha256-YvJIFfTbt5OVDU9nlngVjVQXu58w6IG7os2XdsPvhD8=";
          };

          # reuse phoenix's unpacked AppImage so both clients share one extraction
          inherit (phoenix) contents;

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

            cp -r ${finalAttrs.contents}/usr/share/icons "$out/share/"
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
