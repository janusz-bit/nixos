# Otwarty sterownik jądra NVIDIA w Rust (nvdriver / nvidia_rs, implementacja;
# opcja: my.nvdriver.enable w modules/impl/options.nix).
# Podmienia moduły jądra hardware.nvidia.package na spatchowany nvdriver dla
# Blackwell GB206 (RTX 5060 Laptop GPU, 10de:2d59) na natywnej ścieżce R620
# (620.85.02) z obsługą PRIME/Wayland/Vulkan (patche: temporary-fixes.md #21).
{ inputs, ... }:
{
  flake.modules.nixos.nvdriver =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.my.nvdriver;
      inherit (config.boot) kernelPackages;
      inherit (kernelPackages) kernel nvidiaPackages;

      driverVersion = "620.85.02";
      stock =
        if nvidiaPackages.latest.version == driverVersion then
          nvidiaPackages.latest
        else
          nvidiaPackages.mkDriver {
            version = driverVersion;
            sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
            openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";
            settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
            persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
          };

      nvdriverRev = "c25c91a14c5b8140aca4f0f34fd9393e9a58780b";
      nvdriverSrc = pkgs.fetchFromGitHub {
        owner = "nvdriver";
        repo = "nvdriver";
        rev = nvdriverRev;
        hash = "sha256-RIN5/qzOhrPaS0VvStw8O8xcN169H0/80onJKA6btK0=";
      };

      # Temporary fix #21: przypięte PR-y upstream nvdriver dla GB206 / R620 / Vulkan / PRIME.
      nvdriverPatches = [
        # PR #1549: natywny boot GSP-RM R620 (620.85.02) dla GB202..GB207 (FSP/FMC + class DB).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1549-r620-gb20x.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/3d88f3b3d05d946ef92fd0dcb314a0ddf636d389...30a0c777f0c04873df42a4b165aceb4369570d0f.diff";
          hash = "sha256-1NmzuKVY6/PLCdyhsBPqvNDvVHLQDlJZDn/lC+qzzKQ=";
        })
        # Zgodność PR #1549 z Eng::Sec2 dodanym później na master.
        ./_nvdriver-patches/1549-sec2-compat.patch
        # PR #1548: remap ioctl NVKMS R620 (620.85.02), VblankSemControl FFI i powierzchnie 1D GL.
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1548-r620-nvkms.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/973795fbea431defda1ce22b449c5c294cfa64cc...bb60632a47dae5d12d9df342ecb20fe064c15543.diff";
          hash = "sha256-No/LmdcA0dbCmA6LtJbjPbiT8WakI196/9cgMpEh1+Q=";
        })
        # PR #1620: współdzielone TSG graficzne i kontekst GR (Vulkan / OpenGL / EGL).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1620-graphics-tsg.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/297b1eeaac9d2ad39a59b4c6315a3a4c2221cfd9...9107d2270ffe2c3f4588304969a1a9e3821c2856.diff";
          hash = "sha256-3l62afwhlxWWKq3pRt07pLORzoRL9tAG0ogngQZxIxo=";
        })
        # PR #1352 (commit de3bd1cb): przypinanie stron użytkownika dla NVOS32_FUNCTION_ALLOC_OS_DESCRIPTOR (Vulkan 620 / DLSS).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1352-os-descriptor-pin.patch";
          url = "https://github.com/nvdriver/nvdriver/commit/de3bd1cbbe3e9847f73c4f869a5aa73d0d68810b.diff";
          hash = "sha256-nt0Aq38s2vJIlJGGvFIqSOX1EDXutsYVRXKOP0Q13is=";
        })
        # PR #1785: WC/UC sysmem w nv_rs_rmapi_os_acquire_kms_pages (swapchain Vulkan PRIME Wayland).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1785-prime-wayland-wc-sysmem.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/a818b1ff2c7eda02590f47f10eea3b1e971e3acd...3297f27e2f6fd1ebfbb1d68305a5fbef803b5fe5.diff";
          hash = "sha256-J/lQ78IR6Eil8rIyDLWVYhu23AFeKzFJlQfRvpfD+9M=";
        })
        # PR #1850: poprawne raportowanie regionu i rozmiaru VRAM na GB20x.
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1850-gb20x-fb-heap.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/c25c91a14c5b8140aca4f0f34fd9393e9a58780b...585fbba15ac691187c366330b53dda66386ef655.diff";
          hash = "sha256-RqqHi1iZbtQ6lxehCVpCoZ3ZOvxDxmXZsHd360cS4yk=";
        })
        # PR #1372: obsługa NVPCF_GET_POWER_MODE_INFO (0x13b) z ACPI _DSM dla laptopów.
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1372-laptop-nvpcf.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/3d88f3b3d05d946ef92fd0dcb314a0ddf636d389...acf6efd602e3ebd903181773c99d935a07f9ffac.diff";
          hash = "sha256-8oWgyEDd3RwA4y068K9aKTolEDUm/LU0PB48z6hBtdw=";
        })
        # PR #1210: eksport vidmem DMA-BUF i szybka ścieżka self-import (PRIME).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1210-drm-vidmem-dmabuf.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/9dae93834f3584ee1325aa02c347e6bc1233e898...c26748832eb24e0ec3cdb146de85631b9896b82e.diff";
          excludes = [
            "reports/*"
            "src/nvidia/kernel/rmapi_engine.rs"
          ];
          hash = "sha256-HLkDZv0CcPLJdYPbN79w4RKxaAQKXTvtEhEiOAKz3aQ=";
        })
        # Część rmapi_engine.rs z PR #1210 zrebase'owana na PR #1620.
        ./_nvdriver-patches/1210-rmapi-engine.patch
        # PR #1240: Reverse PRIME (zewnętrzne HDMI w laptopach hybrydowych, 24bpp HDMI).
        (pkgs.fetchpatch {
          name = "nvdriver-pr-1240-laptop-reverse-prime.patch";
          url = "https://github.com/nvdriver/nvdriver/compare/db694c1131086ac21746ee8a091c5fe13e04a434...665e180b185fd7a8a36f48c2216b231be7b6d349.diff";
          excludes = [ "kernel-open/nvidia-modeset/nvidia_rs_modeset.c" ];
          hash = "sha256-5xhVirgN98EDeY+n4Os0bJqorqKN61tCmTz2JdNX2Xo=";
        })
        # Część nvidia_rs_modeset.c z PR #1240 zrebase'owana na master.
        ./_nvdriver-patches/1240-modeset-24bpp.patch
      ];

      rustBin = inputs.rust-overlay.lib.mkRustBin { } pkgs;
      # Zgodne z rust-toolchain.toml w nvdriverRev (bez IFD w ewaluacji flake'a).
      rustChannel = "1.100.0";
      rustTarget = "${kernel.stdenv.hostPlatform.parsed.cpu.name}-unknown-none";
      rustToolchain = rustBin.stable.${rustChannel}.minimal.override {
        targets = [ rustTarget ];
      };

      kdir = "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build";
      kmodMakeFlags = kernelPackages.kernelModuleMakeFlags ++ [
        "KERNEL_UNAME=${kernel.modDirVersion}"
        "KERNEL_SOURCES=${kernel.dev}/lib/modules/${kernel.modDirVersion}/source"
        "KERNEL_OUTPUT=${kdir}"
        "RUSTC=${lib.getExe' rustToolchain "rustc"}"
      ];

      kmod = kernelPackages.stdenv.mkDerivation {
        pname = "nvdriver";
        version = "0.1.0-${builtins.substring 0 8 nvdriverRev}-${kernel.version}";
        src = nvdriverSrc;
        patches = nvdriverPatches;

        nativeBuildInputs = kernel.moduleBuildDependencies ++ [
          rustToolchain
          pkgs.python3
          pkgs.kmod
        ];

        KERNEL_OUTPUT = kdir;
        dontPatchELF = true;
        dontStrip = true;

        # Częściowe linkowanie obiektu Rust wymaga GNU ld/objcopy (również na kernelu clang/LTO),
        # a tools/check_kernel_module.py parsuje wyjście GNU objdump.
        buildPhase = ''
          runHook preBuild
          mkdir -p reports
          export PATH=${pkgs.binutils-unwrapped}/bin:$PATH
          make -j"$NIX_BUILD_CORES" ${lib.escapeShellArgs kmodMakeFlags} \
            -C src/nvidia all \
            LD=${lib.getExe' pkgs.binutils-unwrapped "ld"} \
            OBJCOPY=${lib.getExe' pkgs.binutils-unwrapped "objcopy"}
          make -j"$NIX_BUILD_CORES" ${lib.escapeShellArgs kmodMakeFlags} modules
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          make -j"$NIX_BUILD_CORES" ${lib.escapeShellArgs kmodMakeFlags} \
            -C ${kdir} M="$PWD/kernel-open" \
            INSTALL_MOD_PATH="$out" INSTALL_MOD_DIR=extra/nvdriver modules_install
          runHook postInstall
        '';

        meta = {
          description = "Clean-room Rust Linux kernel driver for NVIDIA GPUs (nvidia_rs)";
          homepage = "https://github.com/nvdriver/nvdriver";
          license = lib.licenses.mit;
          platforms = [ "x86_64-linux" ];
        };
      };

      # Wyciąga bootloader-620.85.02.bin i fmc-620.85.02.bin dla GB202..GB207 wprost z instalatora 620.85.02.
      gb202Firmware = pkgs.stdenvNoCC.mkDerivation {
        pname = "nvdriver-gb202-firmware";
        version = driverVersion;
        inherit (stock) src;

        nativeBuildInputs = with pkgs; [
          python3
          zstd
        ];

        unpackPhase = ''
          runHook preUnpack
          skip=$(sed 's/^skip=//; t; d' "$src")
          mkdir installer
          tail -n +"$skip" "$src" | zstd -dc | tar -x -C installer kernel-open/nvidia/nv-kernel.o_binary
          runHook postUnpack
        '';

        buildPhase = ''
          runHook preBuild
          python3 -I ${nvdriverSrc}/tools/extract_gsp_boot_ucode.py \
            --rm-object installer/kernel-open/nvidia/nv-kernel.o_binary \
            --chip gb202 \
            --suffix ${lib.escapeShellArg driverVersion} \
            --out-dir "$out/lib/firmware/nvidia"
          runHook postBuild
        '';

        dontInstall = true;
        passthru.compressFirmware = false;
      };

      nvdriverPackage = stock.overrideAttrs (old: {
        passthru = old.passthru // {
          open = kmod;
          mod = kmod;
          ibtSupport = true;
        };
      });

      bindDevNodes = pkgs.writeShellApplication {
        name = "nvdriver-bind-dev-nodes";
        runtimeInputs = with pkgs; [
          coreutils
          gawk
          gnugrep
          util-linux
        ];
        text = ''
          exec ${pkgs.runtimeShell} ${nvdriverSrc}/tools/bind_dev_nodes.sh "$@"
        '';
      };

      nvdriverDevnodesStart = pkgs.writeShellApplication {
        name = "nvdriver-devnodes-start";
        runtimeInputs = [
          pkgs.coreutils
          bindDevNodes
        ];
        text = ''
          for _ in $(seq 1 150); do
            [ "$(cat /sys/module/nvidia_rs/initstate 2>/dev/null || true)" != "coming" ] && break
            sleep 0.2
          done
          for _ in $(seq 1 150); do
            [ -c /dev/nvidia-rs-rmapi-ctl ] && break
            sleep 0.2
          done
          exec nvdriver-bind-dev-nodes --bind
        '';
      };
    in
    lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.hardware.nvidia.enabled;
          message = "nvdriver: wymaga włączonego modułu hardware.nvidia (services.xserver.videoDrivers = [ \"nvidia\" ]).";
        }
      ];

      hardware = {
        nvidia = {
          package = lib.mkForce nvdriverPackage;
          # Wyłącza opcje stockowego modułu (NVreg_PreserveVideoMemoryAllocations,
          # NVreg_DynamicPowerManagement, fbdev=1, nvidia-suspend/powerd), których
          # nvidia_rs nie akceptuje albo nie używa w profilu 620.85.02.
          powerManagement.enable = lib.mkForce false;
          powerManagement.finegrained = lib.mkForce false;
          modesetting.enable = lib.mkForce false;
          dynamicBoost.enable = lib.mkForce false;
          moduleParams."nvidia-drm" = lib.mkForce { modeset = 1; };
        };
        firmware = [
          gb202Firmware
        ]
        ++ lib.optional (nvdriverPackage ? firmware) nvdriverPackage.firmware;
      };

      boot = {
        kernelModules = [
          "nvidia_rs"
          "nvidia_rs_modeset"
          "nvidia_rs_drm"
        ];
        extraModprobeConfig = lib.concatStringsSep "\n" [
          "alias nvidia nvidia_rs"
          "alias nvidia_uvm nvidia_rs"
          "alias nvidia_modeset nvidia_rs_modeset"
          "alias nvidia_drm nvidia_rs_drm"
          "alias char-major-195-* nvidia_rs"
          "options nvidia_rs pci_target=* runtime_engines=1 uvm_sysfs_compat=1 ga10x_gsp=1 ga10x_gsp_rm=${driverVersion} driver_version=${driverVersion}"
          "options nvidia_rs_drm modeset=1"
        ];
      };

      services.udev.extraRules = ''
        KERNEL=="nvidia-rs-rmapi-ctl", MODE="0666", SYMLINK+="char/195:255"
        KERNEL=="nvidia-rs-uvm", MODE="0666", SYMLINK+="char/504:0"
        KERNEL=="nvidia-rs-modeset", MODE="0666", SYMLINK+="char/195:254"
        KERNEL=="nvidia-rs-rmapi-gpu[0-9]*", MODE="0666", SYMLINK+="char/195:%n"
        SUBSYSTEM=="drm", KERNEL=="card[0-9]*", DRIVERS=="nvidia_rs", MODE="0660", TAG+="uaccess"
        SUBSYSTEM=="drm", KERNEL=="renderD[0-9]*", DRIVERS=="nvidia_rs", MODE="0666", TAG+="uaccess"
      '';

      # Celowo w przestrzeni montowań hosta (bez PrivateTmp/ProtectSystem): bind_dev_nodes.sh
      # tworzy bind-mounty /dev/nvidia* widoczne dla procesów użytkownika (CUDA/NVML).
      systemd.services.nvdriver-devnodes = {
        description = "Bind-mount węzłów nvidia_rs pod /dev/nvidia*";
        wantedBy = [ "multi-user.target" ];
        after = [
          "systemd-modules-load.service"
          "systemd-udev-trigger.service"
        ];
        before = [
          "display-manager.service"
          "ollama.service"
          "qwen4.service"
          "qwen4-basalt.service"
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = lib.getExe nvdriverDevnodesStart;
          ExecStop = "${lib.getExe bindDevNodes} --unbind";
        };
      };
    };
}
