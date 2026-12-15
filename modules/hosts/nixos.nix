# Host nixos: laptop Lenovo LOQ 15IRX10 (i5-13450HX + RTX 5060, PRIME offload).
# Tu: wybór opcji my.*, tożsamość, dysk (disko + Snapper), rozruch (Limine +
# Secure Boot), specjalizacje (stock, quiet) oraz firewall dla telefonu.
{ inputs, self, ... }:
{
  flake.nixosConfigurations = {
    nixos = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        self.modules.nixos.options
        self.modules.nixos.site
        self.modules.nixos.base
        self.modules.nixos.tailscale
        self.modules.nixos.ai
        self.modules.nixos.desktop
        self.modules.nixos.gaming
        self.modules.nixos.qwen4
        self.modules.nixos.hardware-loq
        inputs.disko.nixosModules.default
        (
          {
            config,
            lib,
            pkgs,
            ...
          }:
          let
            inherit (config.my) site;
            user = config.my.host.defaultUser;
            inherit (site.tailnet) phone;
            tsIface = lib.escapeShellArg config.services.tailscale.interfaceName;

            snapCommon = {
              TIMELINE_CREATE = true;
              TIMELINE_CLEANUP = true;
              TIMELINE_LIMIT_HOURLY = 0;
              TIMELINE_LIMIT_DAILY = 1;
              TIMELINE_LIMIT_WEEKLY = 1;
              TIMELINE_LIMIT_MONTHLY = 0;
              TIMELINE_LIMIT_YEARLY = 0;
            };
          in
          {
            nixpkgs.hostPlatform = "x86_64-linux";
            networking.hostName = "nixos";

            assertions = [
              {
                assertion =
                  config.services.tailscale.enable
                  && config.networking.firewall.enable
                  && !config.networking.nftables.enable;
                message = "nixos: reguły SSH/Brulion na tailscale0 wymagają Tailscale oraz firewalla bez nftables.";
              }
            ];

            my = {
              host = {
                flakeTarget = "nixos";
                defaultUser = site.users.laptop;
                triliumMcpUrl = "http://127.0.0.1:37840/mcp";
              };
              desktop.enable = true;
              gaming.enable = true;
              qwen4.enable = true;
              hardware.loq.enable = true;
              tailscale = {
                enable = true;
                t3codeLaptopRole = "laptop";
              };
              ai = {
                skills = [
                  "brulion"
                  "frontend-design"
                  "manual-qa"
                  "nixos-system"
                  "todo-orchestrator"
                  "todo-orchestrator-init"
                  "todo-orchestrator-status"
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

            # SSH i agenci Brulionu (8790) wyłącznie z adresów tailnetu telefonu.
            services.openssh.openFirewall = false;
            networking.firewall.extraCommands = lib.concatMapStrings (port: ''
              iptables -A nixos-fw -i ${tsIface} -s ${lib.escapeShellArg phone.ipv4} -p tcp --dport ${toString port} -j nixos-fw-accept
              ip6tables -A nixos-fw -i ${tsIface} -s ${lib.escapeShellArg phone.ipv6} -p tcp --dport ${toString port} -j nixos-fw-accept
            '') (config.services.openssh.ports ++ [ 8790 ]);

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
                  root = snapCommon // {
                    SUBVOLUME = "/";
                  };
                  home = snapCommon // {
                    ALLOW_USERS = [ user ];
                    SUBVOLUME = "/home";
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
              stock.configuration =
                { config, lib, ... }:
                {
                  my.hardware.loq = {
                    kwinIgpuRenderOnly = false;
                    thermalLimits.enable = false;
                  };
                  # Nadpisuje 620.85.02 (temporary fix #19) z hardware-loq.nix w specjalizacji awaryjnej.
                  hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.latest;
                };

              # Cichszy tryb z niższymi limitami cieplnymi (PL1 60 W, TCC 90 °C, dGPU 2300 MHz).
              quiet.configuration.my.hardware.loq.thermalLimits = {
                cpuPowerLimitWatts = 60;
                tccOffsetCelsius = 10;
                gpuMaxClockMhz = 2300;
              };
            };
          }
        )
      ];
    };
    default = self.nixosConfigurations.nixos;
  };
}
