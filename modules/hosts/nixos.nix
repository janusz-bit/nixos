# Host nixos: laptop Lenovo LOQ 15IRX10 (i5-13450HX + RTX 5060, PRIME offload).
# Tu: wybór opcji my.*, tożsamość, dysk (disko + Snapper), rozruch (Limine +
# Secure Boot) i specjalizacje (stock, quiet).
{ inputs, self, ... }:
{
  flake.nixosConfigurations = {
    nixos = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        self.nixosModules.default
        inputs.disko.nixosModules.default
        inputs.nixos-hardware.nixosModules.common-cpu-intel
        inputs.nixos-hardware.nixosModules.common-gpu-nvidia
        inputs.nixos-hardware.nixosModules.common-pc-laptop
        inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd
        (
          {
            config,
            pkgs,
            ...
          }:
          let
            inherit (config.my) site;
            user = config.my.host.defaultUser;
            inherit (site.tailnet) phone;
          in
          {
            nixpkgs.hostPlatform = "x86_64-linux";
            networking.hostName = "nixos";

            my = {
              host = {
                flakeTarget = "nixos";
                defaultUser = site.users.laptop;
                triliumMcpUrl = "http://127.0.0.1:37840/mcp";
              };
              desktop.enable = true;
              gaming.enable = true;
              qwen4.enable = true;
              qwen4Basalt.enable = true;
              hardware.loq.enable = true;
              tailscale = {
                enable = true;
                t3codeLaptopRole = "laptop";
                # SSH i agenci Brulionu (8790) wyłącznie z adresów tailnetu telefonu.
                phoneAllowedTCPPorts = config.services.openssh.ports ++ [ 8790 ];
                # Pi Roam (uruchamiany ręcznie) dla telefonu. Port Serve jest dostępny dla całego
                # tailnetu; do telefonu zawęża go dopiero polityka dostępu w panelu Tailscale.
                serve."8799" = {
                  port = 8799;
                  users = [ user ];
                };
              };
              ai = {
                skills = [
                  "babysit-pr"
                  "brulion"
                  "catch-up"
                  "cloud-factory"
                  "council"
                  "cpu-xray"
                  "file-pr"
                  "frontend"
                  "frontend-design"
                  "full-send"
                  "full-stop"
                  "manual-qa"
                  "model-routing"
                  "nixos-system"
                  "todo-orchestrator"
                  "todo-orchestrator-init"
                  "todo-orchestrator-status"
                  "todo-worker"
                  "ub-mode"
                  "ui-ux-pro-max"
                  "wait-for-device"
                  "web-design-guidelines"
                ];
                opencodeModel = "ninfer-qwen4/qwen4-35b-a3b";
              };
            };

            system.stateVersion = "25.11";

            users.users.${user} = {
              isNormalUser = true;
              description = user;
              extraGroups = [
                "networkmanager"
                "wheel"
              ];
              openssh.authorizedKeys.keys = [
                ''from="${phone.ipv4},${phone.ipv6}" ${site.keys.users.phone}''
              ];
            };

            services.openssh.openFirewall = false;

            boot = {
              resumeDevice = "/dev/mapper/swap";
              loader = {
                limine = {
                  enable = true;
                  maxGenerations = 20;
                  secureBoot = {
                    enable = true;
                    autoGenerateKeys = true;
                  };
                  extraEntries = ''
                    /Windows
                      protocol: efi
                      path: uuid(73694715-1b52-4ef1-a4cb-cb512936cd48):/EFI/Microsoft/Boot/bootmgfw.efi
                  '';
                };
                efi.canTouchEfiVariables = true;
              };
            };

            disko.devices.disk.main = {
              device = "/dev/disk/by-id/nvme-WD_BLACK_SN850X_4000GB_244363800090";
              content = {
                type = "gpt";
                partitions = {
                  ESP = {
                    start = "1M";
                    end = "6G";
                    type = "EF00";
                    content = {
                      type = "filesystem";
                      format = "vfat";
                      mountpoint = "/boot";
                      mountOptions = [ "umask=0077" ];
                    };
                  };
                  swap = {
                    size = "36G";
                    content = {
                      type = "luks";
                      name = "swap";
                      settings.allowDiscards = true;
                      content.type = "swap";
                    };
                  };
                  luks = {
                    size = "100%";
                    content = {
                      type = "luks";
                      name = "crypted";
                      settings.allowDiscards = true;
                      content = {
                        type = "btrfs";
                        extraArgs = [ "-f" ];
                        subvolumes = {
                          "/root" = {
                            mountpoint = "/";
                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };
                          "/home" = {
                            mountpoint = "/home";
                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };
                          "/nix" = {
                            mountpoint = "/nix";
                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };
                        };
                      };
                    };
                  };
                };
              };
            };

            services = {
              btrfs.autoScrub.enable = true;
              snapper = {
                snapshotInterval = "daily";
                persistentTimer = true;
                configs = {
                  root = {
                    SUBVOLUME = "/";
                    TIMELINE_CREATE = true;
                    TIMELINE_CLEANUP = true;
                    TIMELINE_LIMIT_HOURLY = 0;
                    TIMELINE_LIMIT_DAILY = 1;
                    TIMELINE_LIMIT_WEEKLY = 1;
                    TIMELINE_LIMIT_MONTHLY = 0;
                    TIMELINE_LIMIT_YEARLY = 0;
                  };
                  home = {
                    ALLOW_USERS = [ user ];
                    SUBVOLUME = "/home";
                    TIMELINE_CREATE = true;
                    TIMELINE_CLEANUP = true;
                    TIMELINE_LIMIT_HOURLY = 0;
                    TIMELINE_LIMIT_DAILY = 1;
                    TIMELINE_LIMIT_WEEKLY = 1;
                    TIMELINE_LIMIT_MONTHLY = 0;
                    TIMELINE_LIMIT_YEARLY = 0;
                  };
                };
              };
            };

            systemd.tmpfiles.rules = [
              "v /.snapshots 0750 root root -"
              "v /home/.snapshots 0750 root root -"
            ];

            environment.systemPackages = with pkgs; [
              sbctl
              btrfs-assistant
            ];

            specialisation = {
              # Awaryjny wpis bez limitów cieplnych, KWIN_RENDER_NODES i sterownika 620.85.02.
              stock.configuration = {
                # Podręcznik NixOS jest w bazie; tu tylko wydłużałby ewaluację i build.
                documentation.nixos.enable = false;
                my.hardware.loq = {
                  kwinIgpuRenderOnly = false;
                  nvidiaDriverWorkaround = false;
                  thermalLimits.enable = false;
                };
              };

              # Cichszy tryb z niższymi limitami cieplnymi (PL1 60 W, TCC 90 °C, dGPU 2300 MHz).
              quiet.configuration = {
                documentation.nixos.enable = false;
                my.hardware.loq.thermalLimits = {
                  cpuPowerLimitWatts = 60;
                  tccOffsetCelsius = 10;
                  gpuMaxClockMhz = 2300;
                };
              };
            };
          }
        )
      ];
    };
    default = self.nixosConfigurations.nixos;
  };
}
