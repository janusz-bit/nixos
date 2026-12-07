# Specjalizacja `stock` laptopa: awaryjna pozycja w menu Limine (pod każdą
# generacją obok „Default”) bez poprawek zasilania z 2026-12-06 — sterownik
# NVIDIA z nixpkgs zamiast 620.85.02 z hardware-LOQ-15IRX10, bez
# KWIN_RENDER_NODES (temporary-fixes.md nr 20) i bez limitów cieplnych
# hardware-LOQ-15IRX10-thermal. Na wypadek, gdyby nowy sterownik, ograniczenie
# render node'a albo limity coś zepsuły (obraz, HDMI na dGPU, uśpienie, gry).
#
# Poprawki zostają w konfiguracji bazowej, bo Limine w NixOS zawsze startuje
# pierwszą pozycję generacji (`default_entry: 1`, czyli bazę), a `update`
# i `update-local` (switch) aktywują bazę; specjalizacja jako domyślna
# wymagałaby nadpisania obu.
#
# Sprawdzenie: w menu Limine „Generation N” → „stock”, po starcie z niej
# `cat /proc/driver/nvidia/version` (wersja z nixpkgs), puste
# `printenv KWIN_RENDER_NODES` i `systemctl status nvidia-clock-limit`
# (brak jednostki). Sterownika nie da się podmienić bez restartu, więc tylko
# przez menu startowe.
_: {
  flake.modules.nixos.nixos-stock = {
    specialisation.stock.configuration =
      { config, lib, ... }:
      {
        customBot = {
          thermalLimits.enable = false;
          kwinIgpuRenderOnly = false;
        };
        # Nadpisuje sterownik 620.85.02 z hardware-LOQ-15IRX10
        # (temporary-fixes.md nr 19) — właśnie jego ma omijać ta pozycja.
        hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.latest;
      };
  };
}
