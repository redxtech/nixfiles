{ den, ... }:

{
  den.aspects.cli = {
    includes = [
      den.aspects.cli-config
      den.aspects.editor
      den.aspects.fish-shell
      den.aspects.git
      den.aspects.gpg
      den.aspects.multiplexer
      den.aspects.nix-index
      den.aspects.prompt
      den.aspects.yazi
    ];

    nixos =
      {
        self',
        config,
        pkgs,
        ...
      }:
      {
        # fish enables this, but it takes so long to build so i'm disabling it
        documentation.man.cache.enable = false;

        programs.bat = {
          enable = true;
          settings.theme = "Dracula";
        };

        programs.fish.useBabelfish = true;

        programs.git.enable = true;
        programs.htop.enable = true;
        programs.tmux.enable = true;

        environment = {
          shellAliases = rec {
            ls = "eza --group-directories-first";
            la = "${ls} -la";
            ll = "${ls} -l";
            l = "${ls} -l";

            cd = "z";

            mkd = "mkdir -pv";
            mv = "mv -v";
            rm = "rm -i";

            vim = "tu";
            vi = vim;
            v = vim;

            nrs = "nh os switch";
            nru = "${nrs} --ask --update";
            snrs = "sudo nixos-rebuild --flake $FLAKE switch";

            hms = "nh home switch";
            hmsu = "${hms} --ask --update";
            hmsb = "${hms} -b backup";
          };

          systemPackages = with pkgs; [
            btop
            curl
            eza
            fastfetch
            fd
            file
            jq
            killall
            mediainfo
            openssl
            procps
            ps_mem
            ripgrep
            rsync
            tealdeer
            wget
            self'.packages.portop
            self'.packages.ramwho
          ];
        };
      };

    homeManager =
      {
        inputs',
        config,
        pkgs,
        lib,
        host,
        ...
      }:
      let
        hasSops = host != null && host ? class;
      in
      lib.mkMerge [
        {
          home = {
            packages = with pkgs; [
              # android-tools # adb
              # appimage-run
              atool # archive tools
              bitwarden-cli # password manager
              bws # bitwarden secrets manager
              cachix # nix cache
              # catdoc # word docs -> text
              comma # run nix commands with ,
              cowsay # make a cow say something
              cpufetch # cpu info
              inputs'.deploy-rs.packages.deploy-rs # deploy nixos configs
              dex # desktop entry launcher
              # diffsitter # better diff
              dig # dns lookup
              doggo # better dig
              dua # better du
              dust # better du
              ente-cli # manage ente from cli
              fd # better find
              ffmpeg-full # media tool
              ffsend # file sharing
              figlet # ascii art
              flatpak # flatpak manager
              frogmouth # markdown reader
              # fx # better jq
              # gallery-dl # download images
              home-assistant-cli # home assistant cli
              hyfetch # neofetch fork
              libnotify # desktop notifications
              libsecret # secrets manager
              libwebp # webp support
              lsof # list open files
              lshw # hardware info
              manix # nix documentation tool
              mediainfo # media info
              micro # text editor
              most # pager
              nixfmt # nix formatter
              nixpkgs-review # nixpkgs PR reviewer
              inputs'.nix-autobahn.packages.nix-autobahn # dynamic executable runner
              nix-du # du for the nix store
              nix-inspect # search nix store
              nix-update # update hashes in nix files
              nodejs # node, npm, and npx
              # onefetch # current repo info
              pciutils # pci info
              pfetch-rs # tiny system info
              pipes-rs # screensaver util
              prettyping # ping with pretty output
              p7zip # 7zip tool
              ramfetch # ram info
              rclone # cloud sync
              rsync # file transfer
              rsyncy # progress bar for rsync
              sd # better sed
              sops # secrets manager
              sshfs # mount ssh filesystems
              steam-run # run binaries in steam FHS
              # streamrip # download music
              sl # teehee
              slurm-nm # network monitor
              tokei # code stats
              trashy # trash manager
              unrar # unarchiver
              unzip # unarchiver
              wl-clipboard # clipboard interaction
              xdg-utils # for xdg-open
              xfce4-exo # protocol handler
              yq-go # jq for yaml
              # vcs # video contact sheet
              # vulnix # nix security checker
              zip # archiver

              # k8s packages
              # TODO: move to k8s aspect ??
              kubectl
              kubectl-cnpg
              kubecolor
              kubectx
              kubeseal
              # telepresence2
            ];

            shellAliases =
              let
                inherit (lib) mkIf;
                hasPackage = pname: lib.any (p: p ? pname && p.pname == pname) config.home.packages;
                hasRipgrep = hasPackage "ripgrep";
                hasNeovim = config.programs.neovim.enable;
              in
              rec {
                # main aliaes
                ls = "eza";
                la = "${ls} -al";
                ll = "${ls} -l";
                l = "${ls} -l";

                mkd = "mkdir -pv";
                mv = "mv -v";
                rm = "rm -i";

                vim = "tu";
                vi = vim;
                v = vim;
                svim = "sudo -e";
                nrt = "nix run $HOME/Code/nvim/tu";

                grep = "grep --color=auto";
                diff = "diff --color=auto";
                ip = "ip --color=auto";

                src = "exec $SHELL";

                # nix
                n = "nix-shell -p";
                nb = "nix build";
                # nd = "nix develop -c $SHELL";
                ndi = "nix develop --impure -c $SHELL";
                ns = "nix shell";
                nf = "nix flake";

                # build nixos iso file
                nbsiso = "nix build .#nixosConfigurations.nixiso.config.formats.iso";

                # home manager
                hm = "home-manager --flake $FLAKE";
                hmsb = "${hm} switch -b backup";
                hmb = "${hm} build";
                hmn = "${hm} news";

                hms = "${pkgs.nh}/bin/nh home switch";

                # replacements
                cat = mkIf (hasPackage "bat") "bat";
                dua = mkIf (hasPackage "dua") "dua interactive";
                kubectl = mkIf (hasPackage "kubecolor") "kubecolor";
                ping = mkIf (hasPackage "prettyping") "prettyping";
                pipes = mkIf (hasPackage "pipes-rs") "piipes-rs";

                # general aliaes
                cik = "clone-in-kitty --type os-window";
                ck = cik;
                deploy = "deploy -s";
                dirties = "watch -d grep -e Dirty: -e Writeback: /proc/meminfo";
                jc = "journalctl -xeu";
                jcu = "journalctl --user -xeu";
                jqless = "jq -C | less -r";
                "inodes-where" = "sudo du --inodes --separate-dirs --one-file-system / | sort -rh | head";
                npr = "npm run";
                ps_mem = "sudo ps_mem";
                rcp = "rclone copy -P --transfers=20";
                rgu = "rg -uu";
                rsync = "rsync --info=progress2 -r";
                shit = "sudo $(fc -ln -1)";
                watchmem = "watch -n3 sudo ps_mem | tail -n+2 | head -n-3 | tail -n30 | tac";
                yt-dlp-docker = "docker run -it --rm -v ./:/data docker.io/bxggs/yt-dlp";
                vrg = mkIf (hasNeovim && hasRipgrep) "nvimrg";

                # fun
                expand-dong = "aunpack";
                starwars = "telnet towel.blinkenlights.nl";
              };

            sessionVariables = {
              DIRENV_LOG_FORMAT = "";
              ENTE_CLI_CONFIG_DIR = "${config.xdg.configHome}/ente";
              FFSEND_HOST = "https://send.super.fish";
              KARAKEEP_SERVER_ADDR = "https://karakeep.super.fish";
              KUBECONFIG = "${config.xdg.configHome}/kube/config";
              PF_INFO = "ascii title os kernel uptime shell term desktop scheme palette";
              PNPM_HOME = "${config.xdg.dataHome}/pnpm";
            };
          };

          programs.atool.enable = true;
          programs.bat.enable = true;
          programs.bash.enable = true;
          programs.fd.enable = true;
          programs.home-manager.enable = true;
          programs.htop.enable = true;
          programs.jq.enable = true;
          programs.ripgrep.enable = true;
          programs.ripgrep-all.enable = true;
          programs.zoxide.enable = true;

          programs.btop = {
            enable = true;
            settings = {
              # color_theme = "dracula";
              theme_background = false;
              presets = "cpu:1:default,proc:0:default cpu:0:default,mem:0:default,net:0:default cpu:0:block,net:0:tty";
              vim_keys = true;
              graph_symbol = "braille";
              shown_boxes = "cpu net proc mem";
              update_ms = 1500;
              proc_sorting = "cpu direct";
              proc_filter_kernel = true;
              disks_filter = "exclude=/boot";
              show_swap = false;
              swap_disk = false;
            };
          };

          programs.cava = {
            enable = true;
            settings = {
              general = {
                autosens = 1;
                bar_width = 3;
                framerate = 144;
                # overshoot = 20;
                # sensitivity = 100;
              };
              input.source = "auto";
              smoothing.monstercat = 1;
            };
          };

          programs.direnv = {
            enable = true;

            enableFishIntegration = true;
            nix-direnv.enable = true;

            config.load_dotenv = true;
          };

          programs.eza = {
            enable = true;
            git = true;
            icons = "auto";
            extraOptions = [
              "--group-directories-first"
              "--header"
            ];
          };

          programs.fzf = {
            enable = true;
            tmux.enableShellIntegration = true;
            historyWidget.command = "";
          };

          programs.pay-respects = {
            enable = true;
            enableFishIntegration = true;
          };

          programs.tealdeer = {
            enable = true;
            settings = {
              display.compact = false;
              updates = {
                auto_update = true;
                auto_update_interval_hours = 168;
              };
            };
          };

          programs.yt-dlp = {
            enable = true;
            package = inputs'.chaotic.packages.yt-dlp_git;

            settings = {
              output = "'[%(release_date>%Y-%m-%d,upload_date>%Y-%m-%d|Unknown)s] %(creator)s - %(title)s.%(ext)s'";
              # format = "best";
              concurrent-fragments = 5;
              write-thumbnail = true;
              audio-multistreams = true;
              prefer-free-formats = true;
              write-subs = true;
              remux-video = "mkv";
              embed-subs = true;
              embed-thumbnail = true;
              embed-metadata = true;
              embed-chapters = true;
              embed-info-json = true;
              sponsorblock-mark = "all";
            };
          };
        }
        (lib.optionalAttrs hasSops {
          # ensure systemd processes restart triggers after sops materializes secrets
          home.activation.atuin-key-ready = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "sops-nix" ] "";

          programs.atuin = {
            enable = true;
            daemon.enable = true;
            forceOverwriteSettings = true;
            settings = {
              sync_address = "https://atuin.super.fish";
              enter_accept = true;
              filter_mode_shell_up_key_binding = "session";
              keymap_mode = "vim-insert";
              dotfiles.enabled = true;
              key_path = config.sops.secrets.atuin-key.path;
              daemon.sync_frequency = 300;
              keys = {
                accept_past_line_start = true;
                accept_with_backspace = true;
              };
              ai = {
                enabled = true;
                endpoint = "https://atuin-ai.super.fish";
              };
            };
          };

          # restart atuin when its encrypted key source changes
          systemd.user.services.atuin-daemon.Unit.X-Restart-Triggers = [
            "${config.sops.secrets.atuin-key.sopsFile}"
          ];

          sops.secrets.atuin-key.sopsFile = ../../../../secrets/users/gabe/secrets.yaml;
        })
      ];
  };

  perSystem =
    { pkgs, ... }:
    {
      # login to atuin, run with `secretspec run -- nix run .#atuin-login`
      apps.atuin-login = {
        type = "app";
        program = pkgs.writeShellApplication {
          name = "atuin-login";
          runtimeInputs = [ pkgs.atuin ];
          text = ''
            : "''${ATUIN_PASSWORD:?ATUIN_PASSWORD must be set}"

            exec atuin login -u gabe -p "$ATUIN_PASSWORD"
          '';
        };
        meta.description = "Log in to the Atuin sync server";
      };
    };

  flake-file.inputs.nix-autobahn = {
    url = "github:lassulus/nix-autobahn";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
