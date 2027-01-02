# Pakiety lokalne repo (overlay local-packages i packages.<system>) oraz skrypt
# flake-update (wejścia flake'a + pakiety aktualizowane przez nix-update).
# cpu-xray i thedarkmod aktualizujemy ręcznie.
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
      jq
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
      for pkg in waywallen-kde-plugin basalt; do
        nix-update --commit --system x86_64-linux -F "$pkg"
      done

      strata=.#packages.x86_64-linux.strata
      strata_old=$(nix eval --raw "$strata.version")
      nix-update --commit --system x86_64-linux -F strata
      strata_ver=$(nix eval --raw "$strata.version")
      strata_engines=$(
        curl -fsSL "https://github.com/Niko1221/Strata/releases/download/v$strata_ver/strata-feed.json" \
          | jq -S --arg ver "$strata_ver" '
              def verkey: [.version | scan("[0-9]+") | tonumber];
              def resolve_url:
                if (.url | contains("://")) then .url
                else "https://github.com/Niko1221/Strata/releases/download/v\($ver)/\(.url)"
                end;
              def pin_release_url:
                sub("/releases/latest/download/"; "/releases/download/v\($ver)/");
              def withdrawn_list:
                if .withdrawn == null then []
                elif (.withdrawn | type) == "array" then .withdrawn
                else (.withdrawn.versions // [])
                end;
              def active($w; $comp; $shape):
                map(select(
                  .platform == "linux-x86_64"
                  and .backend == "cuda"
                  and .variant == "cuda13"
                  and (.version as $v | (any($w[]; .version == $v and (
                    ((.component // "") == "" and (.shape // "") == "")
                    or ($comp != "" and (.component // "") == $comp)
                    or ($shape != "" and (.shape // "") == $shape)
                  )) | not))
                ));
              def pick($w; $comp; $shape):
                active($w; $comp; $shape)
                | if length == 0 then error("missing cuda13 package for \($comp)") else max_by(verkey) end
                | { version, url: resolve_url, sha256 };
              def shape_comp($s):
                if $s == "inkling2" then "strata-inkling"
                else "strata-" + ($s | gsub("_"; "-"))
                end;
              withdrawn_list as $w
              | (.app.platforms["linux-x86_64"] // error("missing linux-x86_64 desktop app")) as $app
              | {
                  app: {
                    version: (.app.version // $ver),
                    url: ($app | resolve_url | pin_release_url),
                    sha256: $app.sha256
                  },
                  engine: (.engine.packages | pick($w; "strata-engine"; "")),
                  shapes: (
                    .shape_engines.packages
                    | group_by(.shape)
                    | map(
                        .[0].shape as $s
                        | active($w; shape_comp($s); $s)
                        | select(length > 0)
                        | { key: $s, value: (max_by(verkey) | { version, url: resolve_url, sha256 }) }
                      )
                    | from_entries
                  )
                }
              | if (.shapes | length) == 0 then error("missing shape_engines") else . end
            '
      )
      printf '%s\n' "$strata_engines" > packages/strata-engines.json
      if ! git diff --quiet -- packages/strata-engines.json; then
        nix build --no-link "$strata"
        if [[ "$strata_old" != "$strata_ver" ]]; then
          amend strata packages/strata-engines.json
        else
          git commit -m "strata: update engines for v$strata_ver" -- packages/strata-engines.json
        fi
      fi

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
