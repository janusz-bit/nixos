# Katalog modeli agentów AI: serwery (ai.providers) i modele (ai.models), które
# repozytorium zna, bez włączania ich: host wybiera je w swoim ai.nix, a ai-harness
# zapisuje wybrane w konfiguracji Prime Agenta, Pi i opencode2. Zdalne: lokalna
# Ollama (także modele chmurowe przez nią), Ollama Cloud i OpenRouter. Lokalny
# na GPU: Qwen4-35B-A3B w kwantyzacji GSQ-RCO IQ3_S z adapterem pętli v2.2
# (T=3, bez LoopCD) z serwera NInfer na żądanie (8087), z oknem 131072 tokeny.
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
        # Serwer NInfer Looped Qwen4-35B-A3B (v2.2, T=3), na żądanie przez
        # nixos-qwen4 (hosts/nixos). Bez --api-key, więc klucz jest formalny;
        # tok myślenia oddaje w reasoning_content.
        ninfer-qwen4 = {
          name = "NInfer Looped Qwen4 (local)";
          apiKey = "ninfer";
          baseUrl = "http://127.0.0.1:8087/v1";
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

        # Qwen4-35B-A3B w kwantyzacji GSQ-RCO IQ3_S z adapterem pętli v2.2
        # (zero-LoRA, T=3, rdzeń warstw 12-27 trzy razy na token, bez LoopCD).
        # Serwer, wagi i flagi w nixos-qwen4 (hosts/nixos), który bierze stąd
        # id, nazwę i okno. Bez --vision (wieża wizyjna zabrałaby VRAM
        # cache'owi ekspertów), więc obrazy dają HTTP 400. Poziomy to te,
        # które przyjmuje szablon czatu modelu; bez effort myśli na "high",
        # "off" wyłącza myślenie.
        qwen4-35b-a3b = {
          provider = "ninfer-qwen4";
          id = "qwen4-35b-a3b";
          name = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_S (local)";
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
      };
    };
}
