# Stałe właściciela i repozytorium wspólne dla wszystkich hostów (deklaracje
# opcji: modules/impl/options.nix). Wartości nie powiela się w modułach; czytają je
# z `config.my.site`. Wyjątki poza modułami: inputs we flake.nix oraz
# modules/_secrets/keys.nix (czytany bezpośrednio przez agenix CLI).
_: {
  flake.modules.nixos.site = {
    my.site = {
      owner = "janusz-bit";
      email = "janusz-bit@proton.me";
      tailnet = {
        domain = "tail1ea20e.ts.net";
        laptop = "100.108.227.25";
        phone = {
          ipv4 = "100.98.93.11";
          ipv6 = "fd7a:115c:a1e0::6432:5d0c";
        };
      };
      repo = {
        name = "nixos";
        path = "/etc/nixos";
      };
      users = {
        laptop = "dinosaur";
        default = "nixos";
        nextcloud = "Janusz Chmaruk";
      };
      locale = {
        timeZone = "Europe/Warsaw";
        defaultLocale = "pl_PL.UTF-8";
        keyMap = "pl2";
        xkbLayout = "pl";
        wifiRegdom = "PL";
        # Geometryczny środek Polski (repo jest publiczne).
        latitude = 52.07;
        longitude = 19.48;
      };
      lan.subnet = "192.168.100.0/24";
      # Literał ścieżki (nie string z self), żeby każdy commit nie zmieniał toplevel.
      secretsDir = ../_secrets;
      keys = import ../_secrets/keys.nix;
    };
  };
}
