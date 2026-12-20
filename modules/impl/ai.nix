# Skille i modele agentów kodujących (Prime Agent, Pi, Claude Code, Codex,
# opencode2, Antigravity) — implementacja opcji my.ai.* z modules/impl/options.nix.
{ inputs, ... }:
{
  flake.modules.nixos.ai =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.my.ai;
      user = config.my.host.defaultUser;
      inherit (pkgs.stdenv.hostPlatform) system;
      brulionCliPkg = inputs.brulion.packages.${system}.brulion-cli;
      primeDir = "${config.users.users.${user}.home}/.prime";
      geminiDir = "${config.users.users.${user}.home}/.gemini";

      nixosSystemSkill =
        let
          nixLdLibs = lib.concatMapStringsSep ", " lib.getName config.programs.nix-ld.libraries;
          servePorts = lib.concatMapStringsSep ", " (
            p: "${p}->127.0.0.1:${toString config.my.tailscale.serve.${p}.port}"
          ) (lib.attrNames config.my.tailscale.serve);
          tsIface = config.services.tailscale.interfaceName;
        in
        pkgs.writeTextDir "SKILL.md" (
          builtins.readFile ../skills/nixos-system/SKILL.md
          + "\n## This host\n\nGenerated at build time (`modules/impl/ai.nix`).\n\n"
          + lib.concatLines (
            [
              "- Hostname `${config.networking.hostName}`, flake output `nixosConfigurations.${config.my.host.flakeTarget}`, platform `${system}`."
              "- NixOS ${config.system.nixos.release}, `system.stateVersion = \"${config.system.stateVersion}\"` (never change), kernel ${config.boot.kernelPackages.kernel.version}."
              "- Main user: `${user}`."
            ]
            ++ lib.optional config.programs.nix-ld.enable "- nix-ld libraries: ${nixLdLibs}."
            ++ lib.optional config.services.desktopManager.plasma6.enable "- Desktop: KDE Plasma 6 on Wayland (Xwayland only)."
            ++ lib.optional config.hardware.nvidia.prime.offload.enableOffloadCmd "- Hybrid GPU (NVIDIA PRIME offload): iGPU default, `nvidia-offload <cmd>` for dGPU."
            ++ lib.optional config.services.ollama.enable "- Ollama listens on `${config.services.ollama.host}:${toString config.services.ollama.port}`."
            ++ lib.optional (
              config.my.tailscale.serve != { }
            ) "- Tailscale Serve (`my.tailscale.serve`): ${servePorts}."
            ++ lib.optional config.my.rpi.enable "- Server SSH: home LAN and `${tsIface}`."
            ++ lib.optional (
              !config.my.rpi.enable && config.services.tailscale.enable
            ) "- SSH on `${tsIface}`: phone tailnet addresses only."
            ++ lib.optional pkgs.stdenv.hostPlatform.isAarch64 "- ARM board (`max-jobs = ${toString config.nix.settings.max-jobs}`, `cores = ${toString config.nix.settings.cores}`): avoid heavy local builds."
          )
        );

      # Kopiujemy do store same podkatalogi skilli (bez całych repo wejść).
      catalog = {
        nixos-system.source = nixosSystemSkill;
        babysit-pr.source = builtins.path {
          name = "babysit-pr-skill";
          path = ../skills/babysit-pr;
        };
        catch-up.source = builtins.path {
          name = "catch-up-skill";
          path = ../skills/catch-up;
        };
        council.source = builtins.path {
          name = "council-skill";
          path = ../skills/council;
        };
        file-pr.source = builtins.path {
          name = "file-pr-skill";
          path = ../skills/file-pr;
        };
        full-send.source = builtins.path {
          name = "full-send-skill";
          path = ../skills/full-send;
        };
        full-stop.source = builtins.path {
          name = "full-stop-skill";
          path = ../skills/full-stop;
        };
        manual-qa.source = builtins.path {
          name = "manual-qa-skill";
          path = ../skills/manual-qa;
        };
        model-routing.source = builtins.path {
          name = "model-routing-skill";
          path = ../skills/model-routing;
        };
        todo-orchestrator.source = builtins.path {
          name = "todo-orchestrator-skill";
          path = ../skills/todo-orchestrator;
        };
        todo-orchestrator-init.source = builtins.path {
          name = "todo-orchestrator-init-skill";
          path = ../skills/todo-orchestrator-init;
        };
        todo-orchestrator-status = {
          source = builtins.path {
            name = "todo-orchestrator-status-skill";
            path = ../skills/todo-orchestrator-status;
          };
          packages = [ pkgs.python3 ];
        };
        wait-for-device.source = builtins.path {
          name = "wait-for-device-skill";
          path = ../skills/wait-for-device;
        };
        brulion = {
          source = "${brulionCliPkg}/share/brulion/agent-skills/brulion";
          packages = [ brulionCliPkg ];
        };
        ub-mode.source = "${inputs.ub-mode}";
        web-design-guidelines.source = builtins.path {
          name = "web-design-guidelines-skill";
          path = "${inputs.vercel-agent-skills}/skills/web-design-guidelines";
        };
        ui-ux-pro-max = {
          source = builtins.path {
            name = "ui-ux-pro-max-skill";
            path = "${inputs.ui-ux-pro-max}/.claude/skills/ui-ux-pro-max";
          };
          packages = [ pkgs.python3 ];
        };
        frontend-design.source = builtins.path {
          name = "frontend-design-skill";
          path = "${inputs.claude-plugins-official}/plugins/frontend-design/skills/frontend-design";
        };
      };

      unknownSkills = lib.filter (n: !(catalog ? ${n})) cfg.skills;
      enabledSkills = lib.genAttrs (lib.filter (n: catalog ? ${n}) cfg.skills) (n: catalog.${n});

      skillLinks = lib.mergeAttrsList (
        map
          (
            dir:
            lib.mapAttrs' (name: s: lib.nameValuePair "${dir}/${name}" { inherit (s) source; }) enabledSkills
          )
          [
            "ai-skills"
            "pi/skills"
            "claude-code/.claude/skills"
            "codex/skills"
            "opencode/skills"
          ]
      );

      primeModels = {
        providers = {
          ollama = {
            api = "openai-completions";
            baseUrl = "http://localhost:11434/v1";
            apiKey = "ollama";
            models = [
              { id = "ornith:35b"; }
              {
                id = "kimi-k3:cloud";
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
              }
            ];
            compat = {
              supportsDeveloperRole = false;
              supportsReasoningEffort = false;
            };
          };
          ollama-cloud = {
            api = "openai-completions";
            baseUrl = "https://ollama.com/v1";
            apiKey = "OLLAMA_API_KEY";
            models = [
              {
                id = "deepseek-v4.1-flash:cloud";
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
              }
              {
                id = "glm-5.3-flash:cloud";
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
              }
            ];
          };
          openrouter = {
            api = "openai-completions";
            baseUrl = "https://openrouter.ai/api/v1";
            apiKey = "OPENROUTER_API_KEY";
            models = [
              {
                id = "deepseek/deepseek-v4.1-flash";
                name = "DeepSeek V4.1 Flash (OpenRouter)";
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
                contextWindow = 1048576;
                maxTokens = 384000;
                cost = {
                  input = 0.15;
                  output = 0.6;
                  cacheRead = 0.003;
                  cacheWrite = 0;
                };
              }
            ];
          };
        }
        // lib.optionalAttrs config.my.qwen4.enable {
          ninfer-qwen4 = {
            api = "openai-completions";
            baseUrl = "http://127.0.0.1:8087/v1";
            apiKey = "ninfer";
            models = [
              {
                id = "qwen4-35b-a3b";
                name = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_XXS Uncensored (local)";
                contextWindow = 131072;
                maxTokens = 16384;
                reasoning = true;
                thinkingLevelMap = {
                  minimal = null;
                  medium = null;
                  max = null;
                  off = "off";
                  low = "low";
                  high = "high";
                  xhigh = "xhigh";
                };
              }
            ];
          };
        }
        // lib.optionalAttrs config.my.qwen4Basalt.enable {
          basalt-qwen4 = {
            api = "openai-completions";
            baseUrl = "http://127.0.0.1:8088/v1";
            apiKey = "basalt";
            models = [
              {
                id = "qwen4-35b-a3b";
                name = "Qwen4-35B-A3B Abliterated NVFP4 (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 16384;
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
                thinkingLevelMap = {
                  minimal = null;
                  medium = null;
                  max = null;
                  off = "none";
                  low = "low";
                  high = "high";
                  xhigh = "xhigh";
                };
              }
            ];
          };
        };
      };

      # Pi wymaga "$NAZWA" dla zmiennych środowiskowych w apiKey.
      piModels = lib.recursiveUpdate primeModels {
        providers = {
          ollama-cloud.apiKey = "$OLLAMA_API_KEY";
          openrouter.apiKey = "$OPENROUTER_API_KEY";
        };
      };

      opencodeProviders =
        lib.optionalAttrs config.my.qwen4.enable {
          ninfer-qwen4 = {
            name = "NInfer Looped Qwen4 (local)";
            package = "@opencode/ai/providers/openai-compatible";
            settings.baseURL = "http://127.0.0.1:8087/v1";
            models.qwen4-35b-a3b = {
              modelID = "qwen4-35b-a3b";
              name = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_XXS Uncensored (local)";
              capabilities = {
                tools = true;
                input = [ "text" ];
                output = [ "text" ];
                reasoning = {
                  supported = true;
                  effort = [
                    "low"
                    "high"
                    "xhigh"
                  ];
                };
              };
              limit = {
                context = 131072;
                output = 16384;
              };
              compatibility.reasoningField = "reasoning_content";
            };
          };
        }
        // lib.optionalAttrs config.my.qwen4Basalt.enable {
          basalt-qwen4 = {
            name = "Basalt Qwen4 Abliterated NVFP4 (local)";
            package = "@opencode/ai/providers/openai-compatible";
            settings.baseURL = "http://127.0.0.1:8088/v1";
            models.qwen4-35b-a3b = {
              modelID = "qwen4-35b-a3b";
              name = "Qwen4-35B-A3B Abliterated NVFP4 (Basalt, local)";
              capabilities = {
                tools = true;
                input = [
                  "text"
                  "image"
                ];
                output = [ "text" ];
                reasoning = {
                  supported = true;
                  effort = [
                    "low"
                    "high"
                    "xhigh"
                  ];
                };
              };
              limit = {
                context = 131072;
                output = 16384;
              };
              compatibility.reasoningField = "reasoning_content";
            };
          };
        };

      opencodeConfig = {
        update = "disable";
        share = "disabled";
      }
      // lib.optionalAttrs (cfg.opencodeModel != null) { model = cfg.opencodeModel; }
      // lib.optionalAttrs (opencodeProviders != { }) { providers = opencodeProviders; };

      primeSettings = {
        defaultProvider = "ollama-cloud";
        defaultModel = "glm-5.3-flash:cloud";
        telemetry.enabled = false;
        skills = [
          "/etc/ai-skills"
          "/etc/ai"
        ];
        mcpServers = lib.optionalAttrs (config.my.host.triliumMcpUrl != null) {
          trilium-notes = {
            type = "http";
            url = config.my.host.triliumMcpUrl;
            bearerTokenEnvVar = "TRILIUM_ETAPI_TOKEN";
          };
        };
      };
      antigravitySkills = {
        entries = lib.optional (enabledSkills != { }) { path = "/etc/ai-skills"; };
      };
    in
    {
      assertions = [
        {
          assertion = unknownSkills == [ ];
          message = "my.ai.skills: nieznane skille: ${lib.concatStringsSep ", " unknownSkills}.";
        }
      ];

      environment = {
        systemPackages = [
          inputs.llm-agents.packages.${system}.prime-agent
        ]
        ++ lib.concatMap (s: s.packages or [ ]) (lib.attrValues enabledSkills);

        sessionVariables = {
          PRIME_AGENT_TELEMETRY = "0";
          DO_NOT_TRACK = "1";
        };

        etc = skillLinks // {
          "prime-agent/settings.json".text = builtins.toJSON primeSettings + "\n";
          "prime-agent/models.json".text = builtins.toJSON primeModels + "\n";
          "pi/models.json".text = builtins.toJSON piModels + "\n";
          "opencode/opencode.json".text = builtins.toJSON opencodeConfig + "\n";
          "antigravity/skills.json".text = builtins.toJSON antigravitySkills + "\n";
        };
      };

      systemd.tmpfiles.rules = [
        "d ${primeDir} 0700 ${user} users - -"
        "d ${primeDir}/agent 0700 ${user} users - -"
        "L+ ${primeDir}/agent/models.json - - - - /etc/prime-agent/models.json"
        "L+ ${primeDir}/agent/settings.json - - - - /etc/prime-agent/settings.json"
        "d ${geminiDir} 0700 ${user} users - -"
        "d ${geminiDir}/config 0700 ${user} users - -"
        "L+ ${geminiDir}/config/skills.json - - - - /etc/antigravity/skills.json"
      ]
      ++ lib.optional (enabledSkills != { }) "d /etc/ai 0755 ${user} root - -";
    };
}
