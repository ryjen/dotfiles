{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.openWebui;
  startScript = pkgs.writeShellScript "open-webui-start" ''
    exec ${lib.getExe pkgs.podman} run --replace --name open-webui \
      -p ${cfg.host}:${toString cfg.port}:8080 \
      -p '[::1]:${toString cfg.port}:8080' \
      -v ${cfg.dataVolume}:/app/backend/data \
      -e DISABLE_OLLAMA_FALLBACK=true \
      -e ENV=prod \
      -e PYTHONUNBUFFERED=1 \
      -e ANONYMIZED_TELEMETRY=false \
      -e OPENAI_API_KEY=${lib.escapeShellArg cfg.openaiApiKey} \
      -e OPENAI_API_BASE_URL=${lib.escapeShellArg cfg.openaiApiBaseUrl} \
      -e HF_HOME=/app/backend/data/cache/embedding/models \
      -e HF_HUB_OFFLINE=1 \
      -e RAG_EMBEDDING_MODEL=sentence-transformers/all-MiniLM-L6-v2 \
      -e SENTENCE_TRANSFORMERS_HOME=/app/backend/data/cache/embedding/models \
      -e USE_EMBEDDING_MODEL_DOCKER=sentence-transformers/all-MiniLM-L6-v2 \
      -e USE_AUXILIARY_EMBEDDING_MODEL_DOCKER=TaylorAI/bge-micro-v2 \
      -e WHISPER_MODEL_DIR=/app/backend/data/cache/whisper/models \
      -e WHISPER_MODEL=base \
      -e OLLAMA_BASE_URL=disabled \
      -e USE_CUDA_DOCKER=true \
      -e USE_OLLAMA_DOCKER=false \
      -e USE_SLIM_DOCKER=true \
      -e TIKTOKEN_CACHE_DIR=/app/backend/data/cache/tiktoken \
      -e TIKTOKEN_ENCODING_NAME=cl100k_base \
      -e UV_LINK_MODE=copy \
      -e HOST=:: \
      -e PORT=8080 \
      -e WEBUI_SECRET_KEY= \
      -e SCARF_NO_ANALYTICS=true \
      -e DO_NOT_TRACK=true \
      -e AUXILIARY_EMBEDDING_MODEL=TaylorAI/bge-micro-v2${
        lib.optionalString (
          cfg.webuiUrl != null
        ) " \\\n      -e WEBUI_URL=${lib.escapeShellArg cfg.webuiUrl}"
      }${
        lib.concatStrings (
          lib.mapAttrsToList (
            name: value: " \\\n      -e ${name}=${lib.escapeShellArg value}"
          ) cfg.extraEnvironment
        )
      } \
      ${lib.escapeShellArg cfg.image}
  '';
in
{
  options.dotfiles.openWebui = {
    enable = lib.mkEnableOption "Open WebUI user service (Podman)";

    image = lib.mkOption {
      type = lib.types.str;
      default = "ghcr.io/open-webui/open-webui:main";
      description = "Container image to run.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Host address to bind.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8888;
      description = "Local host port for the web UI.";
    };

    dataVolume = lib.mkOption {
      type = lib.types.str;
      default = "open-webui-data";
      description = "Podman named volume (or host path) mounted at /app/backend/data.";
    };

    webuiUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "https://callisia.tail4d84c.ts.net";
      description = "Public/base URL for Open WebUI (WEBUI_URL).";
    };

    openaiApiBaseUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://sage.tail4d84c.ts.net";
      description = "OpenAI-compatible backend base URL.";
    };

    openaiApiKey = lib.mkOption {
      type = lib.types.str;
      default = "sage";
      description = "API key sent to the backend (use a non-secret placeholder for local trusted gateways).";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional EnvironmentFile with sensitive or host-specific overrides.";
    };

    extraEnvironment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Extra environment variables passed to the container.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.dotfiles.host.userSystemd.enable;
        message = "dotfiles.openWebui.enable requires Home Manager user systemd support.";
      }
    ];

    systemd.user.services.open-webui = {
      Unit = {
        Description = "Open WebUI (Podman, backend=${cfg.openaiApiBaseUrl})";
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
        Documentation = [ "https://docs.openwebui.com" ];
      };

      Service = {
        Type = "simple";
        ExecStart = "${startScript}";
        Restart = "always";
        RestartSec = "5s";
        EnvironmentFile = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
      };

      Install.WantedBy = [ "default.target" ];
    };
  };
}
