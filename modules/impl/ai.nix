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

      # Upstream trzyma bibliotekę uwag i TASTE.md w katalogu skilla, a ten leży w /nix/store.
      # Dane idą do ~/.local/share/frontend-skill konta, które uruchamia agenta.
      frontendSkill = pkgs.runCommand "frontend-skill" { } ''
        mkdir $out
        cp -r --no-preserve=mode ${inputs.frontend-skill}/{LICENSE,SETUP.md,SKILL.md,agents,scripts} $out
        substituteInPlace $out/scripts/common.py --replace-fail \
          "ROOT = pathlib.Path(__file__).resolve().parent.parent" \
          "ROOT = pathlib.Path.home() / '.local/share/frontend-skill'"
        substituteInPlace $out/SKILL.md \
          --replace-fail "\`feedback/entries.jsonl\` in this skill's folder" "\`~/.local/share/frontend-skill/feedback/entries.jsonl\`" \
          --replace-fail "\`TASTE.md\` exists in this folder" "\`~/.local/share/frontend-skill/TASTE.md\` exists"
        substituteInPlace $out/SETUP.md \
          --replace-fail "\`TASTE.md\` in this folder" "\`~/.local/share/frontend-skill/TASTE.md\`" \
          --replace-fail "\`work/" "\`~/.local/share/frontend-skill/work/"
      '';

      # Pomocnik CLI dla skilla cloud-factory (czysty protokół dialogu w GitHubie, bez tmux).
      cloudAgentPkg = pkgs.symlinkJoin {
        name = "cloud-agent";
        paths = [
          (pkgs.writeShellApplication {
            name = "cloud-agent";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.gh
              pkgs.git
              pkgs.jq
            ];
            text = builtins.readFile ./_cloud-agent/cloud-agent.sh;
          })
          (pkgs.writeTextDir "share/fish/vendor_completions.d/cloud-agent.fish" (
            builtins.readFile ./_cloud-agent/completions.fish
          ))
        ];
      };

      buildSlotPkg = pkgs.writeShellApplication {
        name = "build-slot";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.util-linux
        ];
        text = builtins.readFile ./_build-slot/build-slot.sh;
      };

      # Kopiujemy do store same podkatalogi skilli (bez całych repo wejść).
      catalog = {
        nixos-system = {
          source = nixosSystemSkill;
          # RPi ma własny limit (max-jobs i cores), a jego t3code nie widzi systemPackages.
          packages = lib.optional (!config.my.rpi.enable) buildSlotPkg;
        };
        babysit-pr.source = builtins.path {
          name = "babysit-pr-skill";
          path = ../skills/babysit-pr;
        };
        catch-up.source = builtins.path {
          name = "catch-up-skill";
          path = ../skills/catch-up;
        };
        cloud-factory = {
          source = builtins.path {
            name = "cloud-factory-skill";
            path = ../skills/cloud-factory;
          };
          packages = [ cloudAgentPkg ];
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
        todo-worker.source = builtins.path {
          name = "todo-worker-skill";
          path = ../skills/todo-worker;
        };
        wait-for-device.source = builtins.path {
          name = "wait-for-device-skill";
          path = ../skills/wait-for-device;
        };
        blood = {
          source = "${pkgs.blood}/share/blood/skill";
          packages = [ pkgs.blood ];
        };
        brulion = {
          source = "${brulionCliPkg}/share/brulion/agent-skills/brulion";
          packages = [ brulionCliPkg ];
        };
        cpu-xray = {
          source = "${pkgs.cpu-xray}/share/cpu-xray/skill";
          packages = [ pkgs.cpu-xray ];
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
        frontend = {
          source = frontendSkill;
          packages = [ pkgs.python3 ];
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
        }
        // lib.optionalAttrs config.my.qwen4Basalt.enable {
          basalt-qwen4 = {
            api = "openai-completions";
            baseUrl = "http://127.0.0.1:8088/v1";
            apiKey = "basalt";
            models = [
              {
                id = "qwen4-35b-a3b";
                name = "Swift Qwen4-35B-A3B Heretic ML-Fix NVFP4-Q8PLE (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 32768;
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
              {
                id = "qwen4-35b-a3b-pl";
                name = "Swift Qwen4-35B-A3B Heretic ML-Fix + Polish LoRA (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 32768;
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
              {
                id = "qwen4-35b-a3b-pi";
                name = "Swift Qwen4-35B-A3B Heretic ML-Fix + Pi LoRA (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 32768;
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
              {
                id = "qwen4-35b-a3b-nixos";
                name = "Swift Qwen4-35B-A3B Heretic ML-Fix + NixOS LoRA (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 32768;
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
              {
                id = "nemochonk-nano-95b-a7b-uncensored";
                name = "NemoChonk-Nano-95B-A7B Uncensored MXFP4 (Basalt, local)";
                contextWindow = 131072;
                maxTokens = 32768;
                reasoning = true;
                input = [
                  "text"
                  "image"
                ];
                thinkingLevelMap = {
                  minimal = null;
                  medium = null;
                  off = null;
                  low = "low";
                  high = "high";
                  xhigh = null;
                  max = "max";
                };
              }
            ];
          };
        };
      };

      # Pi Roam czyta /etc/pi/models.json jako politykę urządzenia i odrzuca wpisy z kluczem
      # podanym dosłownie; zwykłe `pi` też rozumie postać `!polecenie`.
      piModels.providers = lib.mapAttrs (
        _: p: p // { apiKey = "!echo ${p.apiKey}"; }
      ) primeModels.providers;

      opencodeProviders = lib.optionalAttrs config.my.qwen4Basalt.enable {
        basalt-qwen4 = {
          name = "Basalt (Qwen4 / NemoChonk, local)";
          package = "@opencode/ai/providers/openai-compatible";
          settings.baseURL = "http://127.0.0.1:8088/v1";
          models = {
            qwen4-35b-a3b = {
              modelID = "qwen4-35b-a3b";
              name = "Swift Qwen4-35B-A3B Heretic ML-Fix NVFP4-Q8PLE (Basalt, local)";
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
                output = 32768;
              };
              compatibility.reasoningField = "reasoning_content";
            };
            qwen4-35b-a3b-pl = {
              modelID = "qwen4-35b-a3b-pl";
              name = "Swift Qwen4-35B-A3B Heretic ML-Fix + Polish LoRA (Basalt, local)";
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
                output = 32768;
              };
              compatibility.reasoningField = "reasoning_content";
            };
            qwen4-35b-a3b-opencode = {
              modelID = "qwen4-35b-a3b-opencode";
              name = "Swift Qwen4-35B-A3B Heretic ML-Fix + OpenCode LoRA (Basalt, local)";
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
                output = 32768;
              };
              compatibility.reasoningField = "reasoning_content";
            };
            qwen4-35b-a3b-nixos = {
              modelID = "qwen4-35b-a3b-nixos";
              name = "Swift Qwen4-35B-A3B Heretic ML-Fix + NixOS LoRA (Basalt, local)";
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
                output = 32768;
              };
              compatibility.reasoningField = "reasoning_content";
            };
            nemochonk-nano-95b-a7b-uncensored = {
              modelID = "nemochonk-nano-95b-a7b-uncensored";
              name = "NemoChonk-Nano-95B-A7B Uncensored MXFP4 (Basalt, local)";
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
                    "max"
                  ];
                };
              };
              limit = {
                context = 131072;
                output = 32768;
              };
              compatibility.reasoningField = "reasoning_content";
            };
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
        defaultProvider = if config.my.qwen4Basalt.enable then "basalt-qwen4" else "ollama";
        defaultModel = if config.my.qwen4Basalt.enable then "qwen4-35b-a3b" else "ornith:35b";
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

      systemd = {
        tmpfiles.rules = [
          "d ${primeDir} 0700 ${user} users - -"
          "d ${primeDir}/agent 0700 ${user} users - -"
          "L+ ${primeDir}/agent/models.json - - - - /etc/prime-agent/models.json"
          "L+ ${primeDir}/agent/settings.json - - - - /etc/prime-agent/settings.json"
          "d ${geminiDir} 0700 ${user} users - -"
          "d ${geminiDir}/config 0700 ${user} users - -"
          "L+ ${geminiDir}/config/skills.json - - - - /etc/antigravity/skills.json"
        ]
        ++ lib.optional (enabledSkills != { }) "d /etc/ai 0755 ${user} root - -";

        services = lib.mkIf (config.my.rpi.enable && enabledSkills ? cloud-factory) {
          t3code.path = [ cloudAgentPkg ];
        };
      };
    };
}
