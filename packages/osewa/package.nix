{
  perSystem =
    {
      pkgs,
      lib,
      packageUpdateScripts,
      ...
    }:
    let
      # TODO: replace this source build and its zig dependency pins with pkgs.libghostty-vt.dev
      # when osewa supports a libghostty-vt release available in nixpkgs
      # the C ABI does not cover snapshot bytes, so verify osewa's snapshot fixtures
      # and reconnect to sessions held by the previous build before dropping the pin
      # https://github.com/rjyo/osewa/blob/v0.1.8/docs/PROTOCOL.md#attach-and-resume
      # https://github.com/ghostty-org/ghostty/blob/main/include/ghostty/vt/snapshot.h
      # https://github.com/ghostty-org/ghostty/pull/13534
      ghosttyRev = "83fb95624b0439ee660c2679b43b38c8b63769cd";
      ghosttyZigDeps = {
        "aro-0.0.0-JSD1QtuBNwCASyBtNF3pqTl_W3oAJQGEVyFAtrBSE_Pa" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/aro-d0c8c4d9c55daa7ef6e40cf0f630a5b5e900989b.tar.gz";
          hash = "sha256-hGxCOwFcqc+1V55j/4rmvMlwvISRHFwA5eK5CHrLaA8=";
        };
        "N-V-__8AAGmZhABbsPJLfbqrh6JTHsXhY6qCaLAQyx25e0XE" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/highway-66486a10623fa0d72fe91260f96c892e41aceb06.tar.gz";
          hash = "sha256-1xn+WAxeQyrz9KA3y4EOCr5Z94mom7J5TNdippPe2Sw=";
        };
        "N-V-__8AADYiAAB_80AWnH1AxXC0tql9thT-R-DYO1gBqTLc" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/pixels-12207ff340169c7d40c570b4b6a97db614fe47e0d83b5801a932dcd44917424c8806.tar.gz";
          hash = "sha256-kXYGO0qn2PfyOYCrRA49BHIgTzdmKhI8SNO1ZKfUYEE=";
        };
        "translate_c-2.0.0-Q_BUWltOBwBYABF84EUL208pIFeUIwbBs29FmVBaafN5" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/translate_c-02ff0c523fb92a38939b04d0145c4a9602a74d56.tar.gz";
          hash = "sha256-13iPyWXUhBQXhF7AKbzKwrVdIrDQrMBNL8OfMyFdde0=";
        };
        "uucode-0.2.0-ZZjBPoGFVgCiflJNFc6Io8xzC67B6PA5bUkk4LT0kCxg" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/uucode-ea62149739404a73c202b48a33bf6dd2af4bd9b0.tar.gz";
          hash = "sha256-dKrRJhFThGSdv5k6pEF2adGZIKxUQssAO30XAtLOFQ8=";
        };
        "N-V-__8AAP5JWgCGP_AD0teWpa4krRvE9VPZzvviGdbmN4jI" = pkgs.fetchzip {
          url = "https://deps.files.ghostty.org/wuffs-7411f488fe2e2c205c3d3b3d28638b7356522930.tar.gz";
          hash = "sha256-sOuwt3R6xG7oqXaA66QGUjFHrEjGnTXjwYs6rSRb+7I=";
        };
      };

      libghostty-vt = pkgs.stdenv.mkDerivation {
        pname = "osewa-libghostty-vt";
        version = builtins.substring 0 7 ghosttyRev;
        src = pkgs.fetchFromGitHub {
          owner = "ghostty-org";
          repo = "ghostty";
          rev = ghosttyRev;
          hash = "sha256-ywmIjwix0P5TC8kD/zTmt82CNrLXMFETaWZj0NirpoM=";
        };
        nativeBuildInputs = [ pkgs.zig_0_17 ];
        # the zig install phase already builds the library
        dontBuild = true;
        postConfigure = ''
          # zig requires real directories for its offline package cache
          mkdir .zig-deps
          ${lib.concatMapAttrsStringSep "\n" (name: src: "cp -r ${src} .zig-deps/${name}") ghosttyZigDeps}
        '';
        dontSetZigDefaultFlags = true;
        zigBuildFlags = [
          "--system"
          ".zig-deps"
          "-Dcpu=baseline"
          "-Doptimize=ReleaseFast"
          "-Dapp-runtime=none"
          "-Demit-lib-vt=true"
          "-Demit-themes=false"
        ];
      };
    in
    {
      packages.osewa = pkgs.rustPlatform.buildRustPackage (finalAttrs: {
        pname = "osewa";
        version = "0.1.8";

        src = pkgs.fetchFromGitHub {
          owner = "rjyo";
          repo = "osewa";
          tag = "v${finalAttrs.version}";
          hash = "sha256-3MJvLRx24ILJObhCWLPvwSoT6OYXFhltLAxzZweYHNo=";
        };

        cargoHash = "sha256-FJZvddnejwewBV/rdh8dripYlfIKpqAA8RVBiKPZqP0=";
        cargoBuildFlags = [
          "-p"
          finalAttrs.pname
        ];
        cargoTestFlags = [
          "-p"
          finalAttrs.pname
        ];
        checkFlags = [ "--test-threads=1" ];

        nativeBuildInputs = [
          pkgs.makeWrapper
          pkgs.pkg-config
        ];
        buildInputs = [ pkgs.aws-lc ];
        nativeCheckInputs = [ pkgs.procps ];
        env = {
          OSEWA_LIBGHOSTTY = "${libghostty-vt}";
          OSEWA_VERSION = finalAttrs.version;
        };

        # the holder's snapshot format depends on the exact ghostty revision
        postPatch = ''
          grep -Fx 'pub const COMMIT: &str = "${ghosttyRev}";' crates/ghostty/src/lib.rs

          # remote commands start with a fixed PATH, even inside the build sandbox
          substituteInPlace crates/paths/src/account.rs --replace-fail \
            '"/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"' \
            '"/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${
              lib.makeBinPath [ pkgs.coreutils ]
            }"'

          # the exit-notice test needs the third client to own the session before typing exit
          substituteInPlace crates/osewa/src/tests/attach.rs \
            --replace-fail 'attach_with(&h, "mac-cccc", None, &["h", &id])' \
                           'attach_with(&h, "mac-cccc", None, &["--take", "h", &id])' \
            --replace-fail 'c.stdin.write("\x14exit 3\r");' 'c.stdin.write("exit 3\r");'
          substituteInPlace crates/osewa/tests/rust_client.rs \
            --replace-fail '"/bin/cat"' '"cat"'
        '';

        postInstall = ''
          # the wrapped basename makes SSH installs download the portable release instead of copying this executable
          wrapProgram "$out/bin/osewa" \
            --suffix PATH : ${
              lib.makeBinPath [
                pkgs.curl
                pkgs.openssh
              ]
            } \
            --set-default OSEWA_AUTO_UPDATE off \
            --run 'if [[ -z ''${XDG_RUNTIME_DIR:-} && -d /run/user/$EUID ]]; then export XDG_RUNTIME_DIR=/run/user/$EUID; fi'
        '';

        doInstallCheck = pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform;
        installCheckPhase = ''
          runHook preInstallCheck
          "$out/bin/osewa" version --json | grep -F '"osewa":"${finalAttrs.version}"'
          runHook postInstallCheck
        '';

        passthru.updateScript = packageUpdateScripts.githubRelease;

        meta = {
          description = "Persistent remote terminals over QUIC and TLS WebSocket";
          homepage = "https://github.com/rjyo/osewa";
          changelog = "https://github.com/rjyo/osewa/releases/tag/v${finalAttrs.version}";
          license = lib.licenses.asl20;
          mainProgram = "osewa";
          platforms = [
            "x86_64-linux"
            "aarch64-linux"
          ];
        };
      });
    };
}
