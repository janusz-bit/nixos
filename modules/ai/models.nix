# Katalog modeli agentów AI: serwery (ai.providers) i modele (ai.models), które
# repozytorium zna, bez włączania ich: host wybiera je w swoim ai.nix, a ai-harness
# zapisuje wybrane w konfiguracji Prime Agenta, Pi i opencode2. Zdalne: lokalna
# Ollama (także modele chmurowe przez nią), Ollama Cloud i OpenRouter. Lokalne
# na GPU: Qwen3.8-Flash-Next (Coder IQ1_M i Gyro-M) i Inkling-2-Mini z serwera
# Strata (tylko NVIDIA) oraz modele z serwerów NInfer na żądanie: Looped
# Ternary Bonsai 2.5 27B PTQ1_0 (adapter v3.1.2, T=3 + LoopCD, drafty MTP) na
# 8081, Inkling 2 Mini Unbound v3.1 na 8083 i Qwen4-35B-A3B (base na 8085,
# uncensored na 8086), wszystkie z oknem 131072 tokeny.
#
# Klucze API wstrzykują wrappery fish z agenix (base/agenix.nix); tu są tylko
# nazwy zmiennych env.
#
# Sprawdzenie: `nix eval --raw .#nixosConfigurations.nixos.config.environment.etc.\"opencode/opencode.json\".text`
# i `nix eval --raw .#nixosConfigurations.nixos.config.environment.etc.\"prime-agent/models.json\".text`;
# po aktywacji `opencode2 models | grep -E 'strata/|ninfer'` (modele są na
# liście także bez działającego serwera).
_: {
  flake.modules.nixos.ai-models =
    {
      config,
      lib,
      ...
    }:
    let
      # Model z myśleniem i obrazem na wejściu (u modeli Ollamy sprawdź
      # w `ollama show <model>`, sekcja Capabilities). Schemat models.json Prime
      # Agenta i Pi zna tylko input "text" i "image" — "video" odrzuca walidator.
      # Model serwera Strata (desktop-ai); oba modele obsługuje ten sam serwer
      # (serve/), więc różnią się tylko id i nazwą.
      strataModel = id: name: {
        provider = "strata";
        inherit id name;
        # Obrazy czyta strata-vision na CPU (domyślne --vision przy <24 GB).
        input = [
          "text"
          "image"
        ];
        context = 131072;
        # Ponad OUTPUT_CAP = 4096, z którym Strata testuje swoje konfiguracje
        # agentów; 1/8 okna jak output_cap w strata_cli/launch/harness.py.
        output = 16384;
        # Poziomy, które serwer przyjmuje (EFFORT w serve/frontend.py; high
        # działa jak xhigh); "none" wyłącza myślenie.
        reasoning = {
          efforts = [
            "low"
            "medium"
            "high"
            "xhigh"
          ];
          offEffort = "none";
        };
      };

      qwen4Model = id: name: {
        provider = "ninfer-qwen4";
        inherit id name;
        context = 131072;
        output = 16384;
        reasoning = {
          efforts = [
            "low"
            "high"
            "xhigh"
          ];
          offEffort = "off";
        };
      };

      visionReasoningModel = provider: id: {
        inherit provider id;
        agents = [
          "prime-agent"
          "pi"
        ];
        reasoning = { };
        input = [
          "text"
          "image"
        ];
      };
    in
    {
      ai.providers = {
        ollama = {
          baseUrl = "http://localhost:11434/v1";
          # Lokalny Ollama ignoruje klucz, ale schemat go wymaga.
          apiKey = "ollama";
          compat = {
            supportsDeveloperRole = false;
            supportsReasoningEffort = false;
          };
        };
        ollama-cloud = {
          baseUrl = "https://ollama.com/v1";
          apiKeyEnv = "OLLAMA_API_KEY";
        };
        openrouter = {
          baseUrl = "https://openrouter.ai/api/v1";
          apiKeyEnv = "OPENROUTER_API_KEY";
        };
        # Serwer `strata launch --family coder --model IQ1_M --context 128k
        # --kv q4_0 --no-api-key` albo `--family gyro` (desktop-ai) na domyślnym
        # porcie 8080. Prime Agent i Pi wymagają klucza; Strata z --no-api-key go
        # ignoruje. Tok myślenia oddaje w reasoning_content.
        # Nie przez `strata connect opencode --write`: pisze format opencode
        # v1 (provider/npm) i zastąpiłby symlink na ten plik zwykłym plikiem.
        strata = {
          name = "Strata (local)";
          apiKey = "strata";
          baseUrl = "http://127.0.0.1:8080/v1";
          reasoningField = "reasoning_content";
        };
        # Serwer NInfer z wag Bonsai i adapterem loop na localhost:8081,
        # uruchamiany na żądanie przez nixos-looped-bonsai (hosts/nixos).
        # Bez --api-key, więc klucz jest formalny; tok myślenia oddaje
        # w reasoning_content. Nie mylić ze Stratą na 8080.
        ninfer = {
          name = "NInfer (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8081/v1";
          reasoningField = "reasoning_content";
        };
        # Drugi serwer NInfer, z wagami Inkling 2 Mini Unbound, na żądanie
        # przez nixos-inkling-unbound (hosts/nixos). Osobny provider, bo
        # ninfer-serve obsługuje jeden model na port; oba serwery wymieniają
        # się na GPU.
        ninfer-inkling = {
          name = "NInfer Inkling (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8083/v1";
          reasoningField = "reasoning_content";
        };
        # Serwery NInfer obu wariantów Qwen4-35B-A3B, na żądanie przez
        # nixos-qwen4 (hosts/nixos); jak wyżej jeden model na port.
        ninfer-qwen4 = {
          name = "NInfer Qwen4 (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8085/v1";
          reasoningField = "reasoning_content";
        };
        ninfer-qwen4-uncensored = {
          name = "NInfer Qwen4 Uncensored (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8086/v1";
          reasoningField = "reasoning_content";
        };
      };

      ai.models = {
        ollama-ornith-35b = {
          provider = "ollama";
          id = "ornith:35b";
          agents = [
            "prime-agent"
            "pi"
          ];
        };
        ollama-kimi-k3-cloud = visionReasoningModel "ollama" "kimi-k3:cloud";
        ollama-cloud-deepseek-v4-1-flash = visionReasoningModel "ollama-cloud" "deepseek-v4.1-flash:cloud";
        ollama-cloud-glm-5-3-flash = visionReasoningModel "ollama-cloud" "glm-5.3-flash:cloud";
        openrouter-deepseek-v4-1-flash =
          visionReasoningModel "openrouter" "deepseek/deepseek-v4.1-flash"
          // {
            name = "DeepSeek V4.1 Flash (OpenRouter)";
            context = 1048576;
            output = 384000;
            # USD za 1M tokenów (cennik OpenRouter).
            cost = {
              input = 0.15;
              output = 0.6;
              cacheRead = 0.003;
              cacheWrite = 0;
            };
          };

        # Przy 128K domyślne KV int8 (1931 MiB) nie zostawia w 8 GB VRAM
        # miejsca na cache ekspertów ani bufory prefillu; q4_0 mieści się na
        # styk (2026-10-26: 131 MiB wolnego po starcie, 55 MiB w trakcie
        # odpowiedzi, 26,7 tok/s). Bez klucza serwer i tak odrzuca strony
        # z przeglądarki (sprawdza Host i Origin).
        qwen3-8-flash-next-coder-iq1_m = strataModel "qwen3.8-flash-next-coder-iq1_m" "Qwen3.8-Flash-Next Coder IQ1_M (local)";
        # Gyro-M TQ2_0: jeden plik GGUF z tablicą n-gramów (pack gyro-gyro-m).
        qwen3-8-flash-next-gyro-gyro-m = strataModel "qwen3.8-flash-next-gyro-gyro-m" "Qwen3.8-Flash-Next Gyro-M TQ2_0 (local)";
        # Gołe `strata launch --context 128k --no-api-key` (silnik inkling2,
        # _strata). Bez myślenia i bez obrazów, więc flagi compat, które
        # podaje Strata (supportsDeveloperRole, supportsReasoningEffort), Pi
        # i tak stosuje tylko do modeli z reasoning.
        inkling-2-mini-sq-20 = {
          provider = "strata";
          id = "inkling-2-mini-sq-20";
          name = "Inkling-2-Mini (Strata, local)";
          context = 131072;
          output = 16384;
        };

        # Jedyny wariant Bonsai w konfiguracji: adapter loop v3.1.2 (T=3
        # + LoopCD) z draftami MTP. Serwer, jego flagi, pobieranie wag
        # i pomiary prędkości: nixos-looped-bonsai (hosts/nixos), który bierze
        # stąd id i okno. Bez --vision, więc obrazy dają HTTP 400.
        # NInfer przyjmuje standardowe poziomy effort i mapuje nieobsługiwane
        # przez szablon na najbliższy; "none" wyłącza myślenie.
        looped-bonsai-mtp = {
          provider = "ninfer";
          id = "looped-bonsai";
          name = "Looped Ternary Bonsai 2.5 27B (local)";
          context = 131072;
          output = 16384;
          reasoning = {
            efforts = [
              "xhigh"
              "medium"
              "low"
            ];
            offEffort = "none";
          };
        };

        # Fine-tune nokeepai bez odmów: odpowiada także na prośby, które
        # oryginał odrzuca, więc tylko do agentów pod własną kontrolą.
        # Serwer, konwersja wag i flagi: nixos-inkling-unbound (hosts/nixos),
        # który bierze stąd id i okno. Bez --vision, więc obrazy dają HTTP 400.
        # Poziomy to te, które szablon Inkling 2 zamienia na liczbę (0,1-0,99);
        # "none" to jego najniższy poziom, który myślenie ogranicza, a nie
        # zawsze wyłącza.
        inkling-2-mini-unbound = {
          provider = "ninfer-inkling";
          id = "inkling-2-mini-unbound";
          name = "Inkling 2 Mini Unbound v3.1 (local)";
          context = 131072;
          output = 16384;
          reasoning = {
            efforts = [
              "minimal"
              "low"
              "medium"
              "high"
              "xhigh"
            ];
            offEffort = "none";
          };
        };

        # Qwen4-35B-A3B: serwery, wagi i flagi w nixos-qwen4 (hosts/nixos),
        # który bierze stąd id, nazwę i okno. Bez --vision (wieża wizyjna
        # zabrałaby VRAM cache'owi ekspertów), więc obrazy dają HTTP 400.
        # Poziomy to te, które przyjmuje szablon czatu modelu; bez effort
        # myśli na "high", "off" wyłącza myślenie.
        qwen4-35b-a3b = qwen4Model "qwen4-35b-a3b" "Qwen4-35B-A3B (local)";
        # Bez odmów (kierunek odmowy usunięty z wag): odpowiada także na
        # prośby, które oryginał odrzuca, więc tylko do agentów pod własną
        # kontrolą.
        qwen4-35b-a3b-uncensored =
          qwen4Model "qwen4-35b-a3b-uncensored" "Qwen4-35B-A3B Uncensored (local)"
          // {
            provider = "ninfer-qwen4-uncensored";
          };
      };

      assertions = lib.mapAttrsToList (name: model: {
        assertion = !(model.enable && model.provider == "strata") || config.hardware.nvidia.enabled;
        message = "ai.models.${name}: Strata ma tylko silnik CUDA, a host nie ma sterownika NVIDIA.";
      }) config.ai.models;
    };
}
