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
        buildDotnetModule
        cargo-xwin
        desktop-file-utils
        directx-shader-compiler
        dotnetCorePackages
        fetchFromGitHub
        fetchpatch
        fontconfig
        gcc
        git
        imagemagick
        libGL
        libxkbcommon
        llvmPackages
        rustup
        umu-launcher
        vulkan-loader
        wayland
        winetricks
        xdg-utils
        ;

      runtimeTools = [
        cargo-xwin
        directx-shader-compiler
        # host C linker for Rust build scripts and proc-macros during cargo-xwin builds
        gcc
        git
        llvmPackages.clang-unwrapped
        llvmPackages.lld
        llvmPackages.llvm
        rustup
        umu-launcher
        winetricks
        xdg-utils
      ];
    in
    {
      packages.americas-launcher = buildDotnetModule (finalAttrs: {
        pname = "americas-launcher";
        version = "0.1.7";

        src = fetchFromGitHub {
          owner = "isaac-btw";
          repo = "AmericasLauncher-linux";
          tag = "v${finalAttrs.version}";
          hash = "sha256-sqRhEpwNLl03VbBlBa5nIP/wzSChwoOfkInDZTRNGKQ=";
        };

        patches = [
          # upstream PR #63: pass Windows exe path to umu-run so runner stdout/stderr reaches play.log
          (fetchpatch {
            url = "https://github.com/isaac-btw/AmericasLauncher-linux/commit/e6c61eb23609dd4c8cdba2aa973052364a1ed369.patch";
            hash = "sha256-ue77cuGYavL9xT0LJBWDsBFN30fNqPKmD9LNkHXiHIc=";
          })
          # upstream PR #66: skip Windows MSVC toolset lookup when building Vodka on Linux
          (fetchpatch {
            url = "https://github.com/isaac-btw/AmericasLauncher-linux/commit/829ed18eafad73d272d6316d9ab28919891a5308.patch";
            hash = "sha256-Q6iZUrs8YGKKQ93HXPZnXUqILdF8x8CH6YkXfBhr7s4=";
          })
        ];

        projectFile = "src/AmericasLauncher.Linux/AmericasLauncher.Linux.csproj";
        nugetDeps = ./deps.json;

        dotnet-sdk = dotnetCorePackages.sdk_10_0;
        dotnet-runtime = dotnetCorePackages.runtime_10_0;

        dotnetFlags = [
          "-p:Version=${finalAttrs.version}"
        ];

        executables = [ "AmericasLauncher" ];

        nativeBuildInputs = [
          desktop-file-utils
          imagemagick
        ];

        # Avalonia.X11's NuGet override adds X11 libs to dotnetRuntimeDeps automatically.
        runtimeDeps = [
          fontconfig
          libGL
          libxkbcommon
          vulkan-loader
          wayland
        ];

        makeWrapperArgs = [
          # avoid inheriting a globally pinned Proton version; let AmericasLauncher and runner scripts pick GE-Proton
          "--unset"
          "PROTONPATH"
          "--suffix"
          "PATH"
          ":"
          (lib.makeBinPath runtimeTools)
        ];

        postInstall = ''
          install -Dm644 packaging/linux/americas-launcher.desktop \
            "$out/share/applications/americas-launcher.desktop"

          mkdir -p "$out/share/icons/hicolor/256x256/apps"
          magick src/AmericasLauncher/assets/logo.png \
            -resize 256x256 -background none -gravity center -extent 256x256 \
            "$out/share/icons/hicolor/256x256/apps/americas-launcher.png"
        '';

        postFixup = ''
          ln -s AmericasLauncher "$out/bin/americas-launcher"
        '';

        doInstallCheck = true;
        installCheckPhase = ''
          runHook preInstallCheck

          desktop-file-validate "$out/share/applications/americas-launcher.desktop"
          test -x "$out/bin/AmericasLauncher"
          test -x "$out/bin/americas-launcher"
          test -s "$out/share/icons/hicolor/256x256/apps/americas-launcher.png"

          runHook postInstallCheck
        '';

        passthru.updateScript = packageUpdateScripts.githubRelease;

        meta = {
          description = "Native Linux launcher for installing, building, and launching community game runners";
          homepage = "https://github.com/isaac-btw/AmericasLauncher-linux";
          changelog = "https://github.com/isaac-btw/AmericasLauncher-linux/releases/tag/v${finalAttrs.version}";
          license = lib.licenses.gpl3Only;
          maintainers = [ lib.maintainers.redxtech ];
          mainProgram = "AmericasLauncher";
          platforms = [ "x86_64-linux" ];
        };
      });
    };
}
