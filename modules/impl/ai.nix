# Skille i modele agentów kodujących (Prime Agent, Pi, Claude Code, Codex,
# opencode2, Antigravity) — implementacja opcji my.ai.* z modules/options.nix.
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
      brulionPkg = inputs.brulion.packages.${system}.default;
      primeDir = "${config.users.users.${user}.home}/.prime";
      geminiDir = "${config.users.users.${user}.home}/.gemini";

      # Kopiuje do store sam podkatalog skilla (bez całego repo wejścia).
      skillDir =
        name: path:
        builtins.path {
          inherit path;
          name = "${name}-skill";
        };

      nixosSystemSkill =
        let
          fact = cond: text: lib.optionalString cond "- ${text}\n";
          nixLdLibs = lib.concatMapStringsSep ", " lib.getName config.programs.nix-ld.libraries;
          servePorts = lib.concatMapStringsSep ", " (
            p: "${p}->127.0.0.1:${toString config.my.tailscale.serve.${p}.port}"
          ) (lib.attrNames config.my.tailscale.serve);
          tsIface = config.services.tailscale.interfaceName;
        in
        pkgs.writeTextDir "SKILL.md" (
          builtins.readFile ../skills/nixos-system/SKILL.md
          + "\n## This host\n\nGenerated at build time (`modules/impl/ai.nix`).\n\n"
          + fact true "Hostname `${config.networking.hostName}`, flake output `nixosConfigurations.${config.my.host.flakeTarget}`, platform `${system}`."
          + fact true "NixOS ${config.system.nixos.release}, `system.stateVersion = \"${config.system.stateVersion}\"` (never change), kernel ${config.boot.kernelPackages.kernel.version}."
          + fact true "Main user: `${user}`."
          + fact config.programs.nix-ld.enable "nix-ld libraries: ${nixLdLibs}."
          + fact config.services.desktopManager.plasma6.enable "Desktop: KDE Plasma 6 on Wayland (Xwayland only)."
          + fact config.hardware.nvidia.prime.offload.enableOffloadCmd "Hybrid GPU (NVIDIA PRIME offload): iGPU default, `nvidia-offload <cmd>` for dGPU."
          + fact config.services.ollama.enable "Ollama listens on `${config.services.ollama.host}:${toString config.services.ollama.port}`."
          + fact (config.my.tailscale.serve != { }) "Tailscale Serve (`my.tailscale.serve`): ${servePorts}."
          + fact config.my.rpi.enable "Server SSH: home LAN and `${tsIface}`."
          + fact (
            !config.my.rpi.enable && config.services.tailscale.enable
          ) "SSH on `${tsIface}`: phone tailnet addresses only."
          + fact pkgs.stdenv.hostPlatform.isAarch64 "ARM board (`max-jobs = ${toString config.nix.settings.max-jobs}`, `cores = ${toString config.nix.settings.cores}`): avoid heavy local builds."
        );

      catalog = {
        nixos-system.source = nixosSystemSkill;
        manual-qa.source = skillDir "manual-qa" ../skills/manual-qa;
        wait-for-device.source = skillDir "wait-for-device" ../skills/wait-for-device;
        brulion = {
          source = "${brulionPkg}/share/brulion/agent-skills/brulion";
          packages = [ brulionPkg ];
        };
        ub-mode.source = "${inputs.ub-mode}";
        web-design-guidelines.source = skillDir "web-design-guidelines" "${inputs.vercel-agent-skills}/skills/web-design-guidelines";
        ui-ux-pro-max = {
          source = skillDir "ui-ux-pro-max" "${inputs.ui-ux-pro-max}/.claude/skills/ui-ux-pro-max";
          packages = [ pkgs.python3 ];
        };
        frontend-design.source = skillDir "frontend-design" "${inputs.claude-plugins-official}/plugins/frontend-design/skills/frontend-design";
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

      oai = baseUrl: apiKey: models: {
        inherit baseUrl apiKey models;
        api = "openai-completions";
      };
      vr = id: {
        inherit id;
        reasoning = true;
        input = [
          "text"
          "image"
        ];
      };

      # Wspólny schemat models.json Prime Agenta i Pi (Pi wymaga "$NAZWA" dla env).
      modelsJson =
        envKey:
        builtins.toJSON {
          providers = {
            ollama =
              oai "http://localhost:11434/v1" "ollama" [
                { id = "ornith:35b"; }
                (vr "kimi-k3:cloud")
              ]
              // {
                compat = {
                  supportsDeveloperRole = false;
                  supportsReasoningEffort = false;
                };
              };
            ollama-cloud = oai "https://ollama.com/v1" (envKey "OLLAMA_API_KEY") [
              (vr "deepseek-v4.1-flash:cloud")
              (vr "glm-5.3-flash:cloud")
            ];
            openrouter = oai "https://openrouter.ai/api/v1" (envKey "OPENROUTER_API_KEY") [
              (
                vr "deepseek/deepseek-v4.1-flash"
                // {
                  name = "DeepSeek V4.1 Flash (OpenRouter)";
                  contextWindow = 1048576;
                  maxTokens = 384000;
                  cost = {
                    input = 0.15;
                    output = 0.6;
                    cacheRead = 0.003;
                    cacheWrite = 0;
                  };
                }
              )
            ];
          }
          // lib.optionalAttrs config.my.qwen4.enable {
            ninfer-qwen4 = oai "http://127.0.0.1:8087/v1" "ninfer" [
              {
                id = "qwen4-35b-a3b";
                name = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_XXS Uncensored (local)";
                contextWindow = 131072;
                maxTokens = 16384;
                reasoning = true;
                thinkingLevelMap =
                  lib.genAttrs [ "minimal" "medium" "max" ] (_: null)
                  // lib.genAttrs [ "off" "low" "high" "xhigh" ] lib.id;
              }
            ];
          };
        }
        + "\n";

      opencodeConfig = {
        update = "disable";
        share = "disabled";
      }
      // lib.optionalAttrs (cfg.opencodeModel != null) { model = cfg.opencodeModel; }
      // lib.optionalAttrs config.my.qwen4.enable {
        providers.ninfer-qwen4 = {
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
      };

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
          "prime-agent/models.json".text = modelsJson lib.id;
          "pi/models.json".text = modelsJson (n: "$" + n);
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
