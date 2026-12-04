{
  perSystem =
    { pkgs, lib, ... }:
    {
      packages.discord-phoenix = pkgs.appimageTools.wrapType2 (finalAttrs: {
        pname = "discord-phoenix";
        version = "0.1.0.2498";

        # keep this build paired with the sunbird loader, which rejects gef01fa9
        src = pkgs.fetchurl {
          url = "https://dl.redeem.saarland/desktop/gd033504/discord-phoenix-linux-x64.AppImage";
          hash = "sha256-NAqMDCyykU265/LyRIrlhRvFadrGG+6Znak1jhG/dyQ=";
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

          cp -r ${finalAttrs.contents}/usr/share/icons "$out/share/"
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
