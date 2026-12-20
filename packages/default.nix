# Pakiety lokalne repo (overlay local-packages i packages.<system>) oraz skrypt
# flake-update (wejścia flake'a + pakiety aktualizowane przez nix-update).
# ninfer i thedarkmod aktualizujemy ręcznie (CUDA / niewersjonowany URL).
pkgs:
let
  local = {
    basalt = pkgs.callPackage ./basalt.nix { };
    helium = pkgs.callPackage ./helium.nix { };
    ninfer = pkgs.callPackage ./ninfer.nix { };
    strata = pkgs.callPackage ./strata.nix { };
    thedarkmod = pkgs.callPackage ./thedarkmod.nix { };
    waywallen = pkgs.callPackage ./waywallen.nix { };
    waywallen-kde-plugin = pkgs.callPackage ./waywallen-kde-plugin.nix { };
  };

  flake-update = pkgs.writeShellApplication {
    name = "flake-update";
    runtimeInputs = with pkgs; [
      git
      nix-update
    ];
    text = ''
      fail() { echo "$*" >&2; exit 1; }
      amend() {
        git diff --quiet -- "$2" && return
        [[ $(git log -1 --format=%s) == "$1: "* ]] || fail "$1: brak commita z pierwszego pasa"
        git commit --quiet --amend --no-edit -- "$2"
      }
      cd "$(git rev-parse --show-toplevel)"
      [[ -f flake.nix && -f packages/default.nix ]] || fail "Uruchom flake-update z katalogu repo."
      [[ -z "$(git status --porcelain)" ]] || fail "Zacommituj lub schowaj zmiany przed aktualizacją."

      nix flake update
      git add -A -- flake.lock
      git diff --cached --quiet || git commit -m "flake.lock: Update"

      for pkg in helium waywallen; do
        nix-update --commit --system x86_64-linux -F "$pkg"
        nix-update --system aarch64-linux -F "$pkg" --version skip
        amend "$pkg" "packages/$pkg.nix"
      done
      for pkg in waywallen-kde-plugin strata basalt; do
        nix-update --commit --system x86_64-linux -F "$pkg"
      done
    '';
  };
in
{
  inherit local flake-update;
}
