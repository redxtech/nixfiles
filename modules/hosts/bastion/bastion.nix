{
  den,
  self,
  inputs,
  ...
}:

{
  den.hosts.x86_64-linux.bastion = {
    users.gabe = { };

    settings = {
      base = {
        hasDisplay = true;
        fs.btrfs = true;
        dockerDNS = [ "192.168.1.1" ];
        dockerStorageDriver = "btrfs";
        useCachy = true;
      };

      network.ip = "192.168.1.55";
      t3-code.allowLan = true;
      tunnel.id = "10f40833-b341-4f16-9920-2b5796744e15";
      tinyauth = {
        secretsFile = ../../../secrets/hosts/bastion/secrets.yaml;
        protectedServices = [
          "agentsview"
          "hermes"
          "traefik"
        ];
      };
      gpu.amd = true;

      monitors = {
        enable = true;
        monitors = [
          {
            name = "DP-1";
            primary = true;
            height = 1440;
            width = 2560;
            rate = 144.;
            workspaces = [
              {
                name = "shell";
                number = 1;
              }
              {
                name = "www";
                number = 2;
              }
              {
                name = "chat";
                number = 3;
              }
              {
                name = "files";
                number = 4;
              }
              {
                name = "five";
                number = 5;
              }
              {
                name = "six";
                number = 6;
              }
            ];
          }
          {
            name = "DP-2";
            height = 1440;
            width = 2560;
            rate = 144.;
            x = 2560;
            workspaces = [
              {
                name = "music";
                number = 7;
              }
              {
                name = "r-www";
                number = 8;
              }
              {
                name = "video";
                number = 9;
              }
              {
                name = "ten";
                number = 10;
              }
            ];
          }
        ];
      };

      audio.devices = [
        {
          name = "Schiit Stack";
          matches = "alsa_output.usb-Schiit_Audio_Schiit_Unison_Modi_Multi_2-00.*";
        }
        # {
        #   name = "Speakers";
        #   matches = "alsa_output.pci-0000_2e_00*";
        # }
        {
          name = "Ultras";
          type = "bluetooth";
          matches = "bluez_output.BC_87_FA_26_3B_97.*";
        }
        {
          name = "Arctis 7 Game";
          matches = "alsa_output.usb-SteelSeries_SteelSeries_Arctis_7-00.stereo-game*";
        }
        {
          name = "Arctis 7 Chat";
          matches = "alsa_output.usb-SteelSeries_SteelSeries_Arctis_7-00.mono-chat*";
        }
        {
          name = "Sunshine Client";
          matches = ".*sink-sunshine-stereo.*";
        }
      ];
    };
  };

  den.aspects.bastion = {
    includes = [
      den.aspects.bastion-fs
      den.aspects.workstation
      den.aspects.network
      den.aspects.tunnel
      den.aspects.tinyauth

      den.aspects.ai
      den.aspects.agentsview
      den.aspects.gpu
      den.aspects.hermes
      den.aspects.network-mounts
      den.aspects.streaming
      den.aspects.sysdvr
    ];

    nixos =
      { config, ... }:
      {
        imports = with inputs.nixos-hardware.nixosModules; [
          common-cpu-amd
          common-gpu-amd
          common-pc-ssd
        ];

        hardware.facter.reportPath = ./facter.json;

        # monitoring.enable = true;

        networking.hostId = "9bc0520d";

        # TODO: migrate to newer??
        system.stateVersion = "23.11";

        backup = {
          btrfs = {
            enable = true;
            subvolumes.gabe-home = "/home/gabe";
          };

          restic = {
            enable = true;
            backups = {
              config = {
                enable = true;
                repoFile = config.sops.secrets.restic_repository_config.path;
                passFile = config.sops.secrets.restic_password.path;
              };
              home = {
                enable = true;
                repoFile = config.sops.secrets.restic_repository_home.path;
                passFile = config.sops.secrets.restic_password.path;
              };
            };
          };
        };

        sops.secrets =
          let
            sopsFile = ../../../secrets/hosts/bastion/secrets.yaml;
          in
          {
            restic_password.sopsFile = sopsFile;
            restic_repository_config.sopsFile = sopsFile;
            restic_repository_home.sopsFile = sopsFile;
          };

        # fix home-manager not working on temp VMs
        # https://github.com/nix-community/home-manager/issues/6364#issuecomment-2965010115
        home-manager.useUserPackages = true;
        # home-manager.backupFileExtension = "bak";

        # from hardware-configuration.nix; nct6775 exposes NCT6797D fan/pump and board sensors
        boot.kernelModules = [
          "kvm-amd"
          "nct6775"
        ];
        boot.initrd.availableKernelModules = [ "usb_storage" ];
      };

    homeManager =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [
          audacity # audio editor
          # beekeeper-studio-ultimate # database manager
          # deluge # torrent client
          ente-desktop # photos app
          # nautilus # file manager
          # neovide # neovim gui
          kdePackages.okular # ebook, pdf, comic, etc. reader
          self.packages.${pkgs.stdenv.hostPlatform.system}.reboot-to-windows # reboot to windows
        ];
      };
  };

  flake-file.inputs.nixos-hardware.url = "github:nixos/nixos-hardware";
}
