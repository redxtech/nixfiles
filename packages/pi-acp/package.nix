{
  perSystem =
    {
      pkgs,
      lib,
      packageUpdateScripts,
      ...
    }:
    {
      packages.pi-acp =
        let
          inherit (pkgs) buildNpmPackage fetchFromGitHub;

          pname = "pi-acp";
          version = "0.0.35";
        in
        buildNpmPackage {
          inherit pname version;

          src = fetchFromGitHub {
            owner = "svkozak";
            repo = pname;
            tag = "v${version}";
            hash = "sha256-/5ga4YEi5GZ95ru+9gDpXp9iWVqmLeInIHddskO4uXg=";
          };

          npmDepsHash = "sha256-BtLtlL0zpoOzN094Wf9GZrpfQm4eVpcITzMxfEeMpKI=";

          passthru.updateScript = packageUpdateScripts.githubRelease;

          meta = {
            description = "ACP adapter for the pi coding agent";
            homepage = "https://github.com/svkozak/pi-acp";
            changelog = "https://github.com/svkozak/pi-acp/releases/tag/v${version}";
            license = lib.licenses.mit;
            maintainers = [ lib.maintainers.redxtech ];
            mainProgram = "pi-acp";
            platforms = lib.platforms.unix;
          };
        };
    };
}
