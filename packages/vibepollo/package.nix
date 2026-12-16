{
  perSystem =
    {
      pkgs,
      lib,
      packageUpdateScripts,
      ...
    }:
    let
      inherit (pkgs)
        amf-headers
        autoAddDriverRunpath
        autoPatchelfHook
        avahi
        boost189
        buildNpmPackage
        cmake
        config
        coreutils
        curl
        fetchFromGitHub
        fetchNpmDeps
        fetchzip
        gtk3
        libayatana-appindicator
        libcap
        libdatrie
        libdrm
        libepoxy
        libevdev
        libffi
        libgbm
        libglvnd
        libjpeg
        libnotify
        libopus
        libpng
        libpulseaudio
        libselinux
        libsepol
        libthai
        libuuid
        libva
        libvdpau
        libwebp
        libx11
        libxcb
        libxdmcp
        libxext
        libxfixes
        libxi
        libxkbcommon
        libxrandr
        libxtst
        makeBinaryWrapper
        miniupnpc
        ninja
        nlohmann_json
        numactl
        openssl
        pcre2
        pipewire
        pkg-config
        python3
        qt6
        shaderc
        sqlite
        stdenv
        svt-av1
        udevCheckHook
        vulkan-loader
        wayland
        wayland-scanner
        ;

      cudaSupport = config.cudaSupport;
      cudaPackages = pkgs.cudaPackages or { };
      stdenv' = if cudaSupport then cudaPackages.backendStdenv else stdenv;

      # Vibepollo pins Nonary/build-deps for its Linux FFmpeg binaries.
      ffmpegPrebuilt = fetchzip {
        url = "https://github.com/Nonary/build-deps/releases/download/v2026.516.30821-nonary.1/Linux-x86_64-ffmpeg.tar.gz";
        hash = "sha256-XOKHr10mWXsqPdg/WV2D9g19b3pFHfNOLpRZ7Pyg7jI=";
      };

      version = "2.24.36";

      vibepolloSrc = fetchFromGitHub {
        owner = "Nonary";
        repo = "Vibepollo";
        tag = version;
        hash = "sha256-Mj3xxLNQl9GXOpVlwN0SmNh4ZXzfuPf+PIbu3p07Wrc=";
        fetchSubmodules = true;
      };

      uiLegacyNpmDeps = fetchNpmDeps {
        name = "vibepollo-ui-legacy-${version}-npm-deps";
        src = "${vibepolloSrc}/src_assets/common/assets/web-legacy";
        hash = "sha256-xTh4IcoX1LKUIhUKMcZW/32Zm3alx04DFOGElP322uw=";
      };
    in
    {
      packages.vibepollo = stdenv'.mkDerivation (finalAttrs: {
        pname = "vibepollo";
        inherit version;

        __structuredAttrs = true;
        strictDeps = true;

        src = vibepolloSrc;

        uiLegacy = buildNpmPackage {
          inherit (finalAttrs) src version;
          pname = "vibepollo-ui-legacy";
          npmRoot = "src_assets/common/assets/web-legacy";
          npmDeps = uiLegacyNpmDeps;

          env.SUNSHINE_LEGACY_WEB_OUTPUT_DIR = "dist";

          preBuild = ''
            pushd src_assets/common/assets/web-legacy
          '';

          postBuild = ''
            popd
          '';

          installPhase = ''
            runHook preInstall

            mkdir -p "$out"
            cp -a src_assets/common/assets/web-legacy/dist/. "$out"/

            runHook postInstall
          '';
        };

        uiV2 = buildNpmPackage {
          inherit (finalAttrs) src version;
          pname = "vibepollo-ui";
          npmRoot = "src_assets/common/assets/web";
          npmDeps = fetchNpmDeps {
            name = "vibepollo-ui-${finalAttrs.version}-npm-deps";
            src = "${finalAttrs.src}/src_assets/common/assets/web";
            hash = "sha256-QBFQRhp6QFJZgOU2mQNj/yGA+mZm0wF7GRDgeVP4olA=";
          };

          env.SUNSHINE_WEB_OUTPUT_DIR = "dist";

          preBuild = ''
            # web imports components from ../web-legacy, so vue-tsc needs its dependencies.
            npm_config_cache=${uiLegacyNpmDeps} \
              npm ci --prefix src_assets/common/assets/web-legacy --ignore-scripts --offline
            pushd src_assets/common/assets/web
          '';

          postBuild = ''
            popd
          '';

          installPhase = ''
            runHook preInstall

            mkdir -p "$out"
            cp -a src_assets/common/assets/web/dist/. "$out"/

            runHook postInstall
          '';
        };

        postPatch = ''
          # Web UI bundles are built offline via buildNpmPackage.
          cat > cmake/targets/web.cmake <<'EOF'
          add_custom_target(web_ui)
          EOF

          # Use nixpkgs Boost instead of FetchContent; system is header-only in Boost >= 1.89.
          sed -i -E 's/set\(BOOST_VERSION "[^"]*"\)/set(BOOST_VERSION "${boost189.version}")/' \
            cmake/dependencies/Boost_Sunshine.cmake
          substituteInPlace cmake/dependencies/Boost_Sunshine.cmake \
            --replace-fail '        system' ""
          echo 'set(FETCH_CONTENT_BOOST_USED TRUE)' >> cmake/dependencies/Boost_Sunshine.cmake

          # Disable the machine-host KWin GPU bridge that installs into /usr/lib.
          substituteInPlace CMakeLists.txt \
            --replace-fail 'set(BUILD_VIBESHINE_KWIN_GPU_BRIDGE ON CACHE BOOL' \
                           'set(BUILD_VIBESHINE_KWIN_GPU_BRIDGE OFF CACHE BOOL'
          substituteInPlace cmake/dependencies/common.cmake \
            --replace-fail 'set(BUILD_VIBESHINE_KWIN_GPU_BRIDGE ON CACHE BOOL' \
                           'set(BUILD_VIBESHINE_KWIN_GPU_BRIDGE OFF CACHE BOOL'

          # Link standard NixOS libgcc/libstdc++ dynamically.
          substituteInPlace cmake/targets/linux.cmake \
            --replace-fail '-static-libgcc' "" \
            --replace-fail '-static-libstdc++' ""

          # Skip machine-host / DKMS / FHS /usr installation steps; package standalone binary & assets.
          substituteInPlace cmake/packaging/linux.cmake \
            --replace-fail 'find_package(Systemd)' "" \
            --replace-fail 'find_package(Udev)' "" \
            --replace-fail 'if(CMAKE_SYSTEM_NAME STREQUAL "Linux")' 'if(FALSE)'

          substituteInPlace cmake/packaging/linux_desktop_tray.cmake \
            --replace-fail 'if(NOT CMAKE_SYSTEM_NAME STREQUAL "Linux"' 'if(TRUE'

          substituteInPlace packaging/linux/io.github.Nonary.vibepollo.desktop \
            --replace-fail '/usr/bin/env systemctl start --u app-@PROJECT_FQDN@' 'vibepollo'

          substituteInPlace cmake/prep/special_package_configuration.cmake \
            --replace-fail '/bin/sleep' '${lib.getExe' coreutils "sleep"}'

          # NixOS security.wrappers passes capabilities via the ambient set, which
          # populates Effective and Inheritable on execve. Allow clearing them down
          # to the permitted-only sanitized set as long as no extra permitted caps exist.
          substituteInPlace src/platform/linux/capability_sanitizer.h \
            --replace-fail 'const int entry_comparison = cap_compare(original, sanitized);' \
                           'cap_t original_permitted = cap_dup(original); const int entry_comparison = (!original_permitted || cap_clear_flag(original_permitted, CAP_EFFECTIVE) != 0 || cap_clear_flag(original_permitted, CAP_INHERITABLE) != 0) ? -1 : cap_compare(original_permitted, sanitized); if (original_permitted) cap_free(original_permitted);'
        '';

        nativeBuildInputs = [
          cmake
          ninja
          pkg-config
          (python3.withPackages (ps: [
            ps.jinja2
            ps.setuptools
          ]))
          makeBinaryWrapper
          qt6.wrapQtAppsHook
          wayland-scanner
          shaderc
          autoPatchelfHook
        ]
        ++ lib.optionals cudaSupport [
          autoAddDriverRunpath
          cudaPackages.cuda_nvcc
          (lib.getDev cudaPackages.cuda_cudart)
        ];

        buildInputs = [
          amf-headers
          avahi
          boost189
          curl
          gtk3
          libayatana-appindicator
          libcap
          libdatrie
          libdrm
          libepoxy
          libevdev
          libffi
          libgbm
          libjpeg
          libnotify
          libopus
          libpng
          libpulseaudio
          libselinux
          libsepol
          libthai
          libuuid
          libva
          libvdpau
          libwebp
          libx11
          libxcb
          libxdmcp
          libxext
          libxfixes
          libxi
          libxkbcommon
          libxrandr
          libxtst
          miniupnpc
          nlohmann_json
          numactl
          openssl
          pcre2
          pipewire
          qt6.qtbase
          qt6.qtsvg
          sqlite
          svt-av1
          vulkan-loader
          wayland
        ]
        ++ lib.optionals cudaSupport [
          cudaPackages.cuda_cudart
        ];

        runtimeDependencies = [
          avahi
          libgbm
          libglvnd
          libxrandr
          libxcb
        ];

        cmakeFlags = [
          "-Wno-dev"
          (lib.cmakeBool "BOOST_USE_STATIC" false)
          (lib.cmakeBool "BUILD_DOCS" false)
          (lib.cmakeBool "BUILD_TESTS" false)
          (lib.cmakeFeature "SUNSHINE_PUBLISHER_NAME" "Nonary")
          (lib.cmakeFeature "SUNSHINE_PUBLISHER_WEBSITE" "https://github.com/Nonary/Vibepollo")
          (lib.cmakeFeature "SUNSHINE_PUBLISHER_ISSUE_URL" "https://github.com/Nonary/Vibepollo/issues")
          (lib.cmakeFeature "FFMPEG_PREPARED_BINARIES" "${ffmpegPrebuilt}")
          (lib.cmakeBool "GLAD_SKIP_PIP_INSTALL" true)
          (lib.cmakeBool "UDEV_FOUND" true)
          (lib.cmakeBool "SYSTEMD_FOUND" true)
          (lib.cmakeFeature "UDEV_RULES_INSTALL_DIR" "lib/udev/rules.d")
          (lib.cmakeFeature "SYSTEMD_USER_UNIT_INSTALL_DIR" "lib/systemd/user")
          (lib.cmakeFeature "SYSTEMD_MODULES_LOAD_DIR" "lib/modules-load.d")
          (lib.cmakeFeature "SUNSHINE_ASSETS_DIR" "share/vibepollo")
          (lib.cmakeFeature "SUNSHINE_EXECUTABLE_PATH" "${placeholder "out"}/bin/vibepollo")
        ]
        ++ lib.optionals (!cudaSupport) [
          (lib.cmakeBool "SUNSHINE_ENABLE_CUDA" false)
          (lib.cmakeBool "CUDA_FAIL_ON_MISSING" false)
        ];

        env = {
          BUILD_VERSION = finalAttrs.version;
          BRANCH = "master";
          COMMIT = finalAttrs.src.rev;
        };

        preBuild = ''
          mkdir -p assets/web
          cp -r ${finalAttrs.uiLegacy}/. assets/web/
          chmod -R u+w assets/web
          mkdir -p assets/web/v2
          cp -r ${finalAttrs.uiV2}/. assets/web/v2/
        '';

        ninjaFlags = [ "sunshine" ];

        installPhase = ''
          runHook preInstall

          cmake --install .

          runHook postInstall
        '';

        dontWrapQtApps = true;

        postFixup = ''
          wrapProgram $out/bin/vibepollo \
            "''${qtWrapperArgs[@]}" \
            ${lib.optionalString cudaSupport "--set LD_LIBRARY_PATH ${lib.makeLibraryPath [ vulkan-loader ]}"}
        '';

        doInstallCheck = true;
        nativeInstallCheckInputs = [ udevCheckHook ];

        passthru.updateScript = packageUpdateScripts.githubTag;

        meta = {
          description = "Self-hosted game stream host for Moonlight (Apollo/Sunshine fork)";
          homepage = "https://github.com/Nonary/Vibepollo";
          changelog = "https://github.com/Nonary/Vibepollo/releases/tag/${finalAttrs.version}";
          license = lib.licenses.gpl3Only;
          mainProgram = "vibepollo";
          platforms = [ "x86_64-linux" ];
        };
      });
    };
}
