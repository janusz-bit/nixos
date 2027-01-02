# Pakiety lokalne repo (overlay local-packages i packages.<system>) oraz skrypt
# flake-update (wejścia flake'a + pakiety aktualizowane przez nix-update).
# cpu-xray, thedarkmod i tymczasowo basalt (temporary-fixes.md #27) aktualizujemy ręcznie.
pkgs:
let
  local = {
    basalt = pkgs.callPackage ./basalt.nix { };
    blood = pkgs.callPackage ./blood.nix { };
    cpu-xray = pkgs.callPackage ./cpu-xray.nix { };
    helium = pkgs.callPackage ./helium.nix { };
    pi-roam = pkgs.callPackage ./pi-roam.nix { };
    strata = pkgs.callPackage ./strata.nix { };
    thedarkmod = pkgs.callPackage ./thedarkmod.nix { };
    waywallen = pkgs.callPackage ./waywallen.nix { };
    waywallen-kde-plugin = pkgs.callPackage ./waywallen-kde-plugin.nix { };
  };

  flake-update = pkgs.writeShellApplication {
    name = "flake-update";
    runtimeInputs = with pkgs; [
      curl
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
      nix-update --commit --system x86_64-linux -F blood --use-github-releases --version-regex '^v([0-9]+\.[0-9]+\.[0-9]+)$'
      nix-update --system aarch64-linux -F blood --version skip
      amend blood packages/blood.nix
      for pkg in waywallen-kde-plugin strata; do
        nix-update --commit --system x86_64-linux -F "$pkg"
      done

      # pi-roam: manifest kanału stable jest pinem, nix-update go nie obsługuje.
      roam=.#packages.x86_64-linux.pi-roam
      old=$(nix eval --raw "$roam.version")
      curl -fsSL https://dl.earendil.com/pi-roam/stable/manifest.json -o packages/pi-roam.json
      if ! git diff --quiet -- packages/pi-roam.json; then
        nix build --no-link "$roam"
        git commit -m "pi-roam: $old -> $(nix eval --raw "$roam.version")" -- packages/pi-roam.json
      fi
    '';
  };
in
{
  inherit local flake-update;
}
