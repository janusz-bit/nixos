# Katalog modeli agentów AI: serwery (ai.providers) i modele (ai.models), które
# repozytorium zna, bez włączania ich: host wybiera je w swoim ai.nix, a ai-harness
# zapisuje wybrane w konfiguracji Prime Agenta, Pi i opencode2. Zdalne: lokalna
# Ollama (także modele chmurowe przez nią), Ollama Cloud i OpenRouter. Lokalne
# na GPU: Qwen4-35B-A3B z adapterem pętli T=3 z serwerów NInfer na żądanie
# (looped na 8087, looped OBLITERATED na 8086), z oknem 131072 tokeny.
#
# Klucze API wstrzykują wrappery fish z agenix (base/agenix.nix); tu są tylko
# nazwy zmiennych env.
#
# Sprawdzenie: `nix eval --raw .#nixosConfigurations.nixos.config.environment.etc.\"opencode/opencode.json\".text`
# i `nix eval --raw .#nixosConfigurations.nixos.config.environment.etc.\"prime-agent/models.json\".text`;
# po aktywacji `opencode2 models | grep ninfer` (modele są na liście także bez
# działającego serwera).
_: {
  flake.modules.nixos.ai-models =
    _:
    let
      qwen4Model = provider: id: name: {
        inherit provider id name;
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

      # Model z myśleniem i obrazem na wejściu (u modeli Ollamy sprawdź
      # w `ollama show <model>`, sekcja Capabilities). Schemat models.json Prime
      # Agenta i Pi zna tylko input "text" i "image" — "video" odrzuca walidator.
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
        # Serwery NInfer wariantów Qwen4-35B-A3B, na żądanie przez
        # nixos-qwen4 (hosts/nixos). Bez --api-key, więc klucz jest formalny;
        # tok myślenia oddają w reasoning_content. Osobny provider na każdy
        # serwer, bo ninfer-serve obsługuje jeden model na port; serwery
        # wymieniają się na GPU.
        ninfer-qwen4-looped = {
          name = "NInfer Looped Qwen4 (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8087/v1";
          reasoningField = "reasoning_content";
        };
        ninfer-qwen4-obliterated-looped = {
          name = "NInfer Looped Qwen4 OBLITERATED (local)";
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

        # Qwen4-35B-A3B z adapterem pętli (T=3, rdzeń warstw 12-27 trzy razy
        # na token): lepszy w kodzie i matematyce, wolniejszy od modelu bez
        # pętli. Serwery, wagi i flagi w nixos-qwen4 (hosts/nixos), który
        # bierze stąd id, nazwę i okno. Bez --vision (wieża wizyjna zabrałaby
        # VRAM cache'owi ekspertów), więc obrazy dają HTTP 400. Poziomy to te,
        # które przyjmuje szablon czatu modelu; bez effort myśli na "high",
        # "off" wyłącza myślenie.
        qwen4-35b-a3b-looped =
          qwen4Model "ninfer-qwen4-looped" "qwen4-35b-a3b-looped"
            "Looped Qwen4-35B-A3B (local)";
        # Wagi OBLITERATED (odmowy usunięte z wag): odpowiada także na prośby,
        # które oryginał odrzuca, więc tylko do agentów pod własną kontrolą.
        qwen4-35b-a3b-obliterated-looped =
          qwen4Model "ninfer-qwen4-obliterated-looped" "qwen4-35b-a3b-obliterated-looped"
            "Looped Qwen4-35B-A3B OBLITERATED (local)";
      };
    };
}
