{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.headroom;
in
{
  options.dotfiles.headroom = {
    proxy = {
      enable = lib.mkEnableOption "Headroom proxy user service";

      port = lib.mkOption {
        type = lib.types.port;
        default = 8787;
        description = "Port for the Headroom proxy.";
      };

      host = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Host address for the Headroom proxy.";
      };

      package = lib.mkOption {
        type = lib.types.str;
        default = "${config.home.homeDirectory}/.local/libexec/headroom-proxy";
        description = "Path to the Headroom proxy launcher. The launcher prefers uv tool-installed Headroom and falls back to the legacy pip global during migration.";
      };

      upstreamUrl = lib.mkOption {
        type = lib.types.str;
        default = "http://127.0.0.1:8080/v1";
        example = "https://sage.tail4d84c.ts.net/v1";
        description = ''
          OpenAI/Anthropic-compatible upstream the Headroom proxy forwards to.

          Defaults to the loopback Dubnium Supervisor Gateway. On remote
          clients, point this at the Tailscale-published Supervisor Gateway.
          Do not configure Headroom against raw llama.cpp/vLLM endpoints.
        '';
      };
    };

    mcp = {
      enable = lib.mkEnableOption "Headroom MCP server tool registration";

      package = lib.mkOption {
        type = lib.types.str;
        default = "${config.home.homeDirectory}/.local/libexec/headroom-mcp";
        description = ''
          Path to the Headroom MCP launcher. Runs `headroom mcp serve`, which
          exposes the headroom_compress, headroom_retrieve, and headroom_stats
          tools to MCP clients.

          Requires Headroom installed with the `mcp` extra
          (`pip install "headroom-ai[mcp]"` or the equivalent uv tool install).
        '';
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.proxy.enable {
      home.file.".local/libexec/headroom-proxy" = {
        source = ../../files/home/.local/libexec/headroom-proxy;
        executable = true;
      };
    })

    # MCP is a stdio server launched on demand by each client, not a background
    # daemon, so it installs the launcher without a systemd user service.
    (lib.mkIf cfg.mcp.enable {
      home.file.".local/libexec/headroom-mcp" = {
        source = ../../files/home/.local/libexec/headroom-mcp;
        executable = true;
      };
    })

    # Register the Headroom MCP server with OpenCode as a managed MCP entry.
    # The launcher already runs `<headroom> mcp serve "$@"`, so the MCP command
    # is the launcher path alone; adding "mcp serve" here would pass a second
    # subcommand and fail to start. Headroom owns the launcher path, so clients
    # never hardcode a uv tool location. This is inert when OpenCode is disabled.
    (lib.mkIf cfg.mcp.enable {
      dotfiles.opencode.mcp.headroom = {
        type = "local";
        command = [ cfg.mcp.package ];
      };
    })

    (lib.mkIf cfg.proxy.enable {
      systemd.user.services.headroom-proxy = {
        Unit = {
          Description = "Headroom context compression proxy";
          Documentation = "https://headroom-docs.vercel.app";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
        };

        Service = {
          Type = "simple";
          ExecStart =
            "${cfg.proxy.package} --host ${cfg.proxy.host} --port ${toString cfg.proxy.port}"
            + " --backend litellm-openai"
            # Settings with no environment variable. These were previously
            # expressed as HEADROOM_* variables that headroom 0.31 never
            # reads, so they were silently inert.
            + " --memory"
            + " --no-learn"
            + " --no-read-lifecycle"
            + " --code-graph";
          Restart = "always";
          RestartSec = "5s";
          Environment = [
            "PATH=%h/.local/bin:%h/.local/share/pip/bin:%h/.venv/bin"
            "LD_LIBRARY_PATH=${lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]}"
            "HEADROOM_BACKEND=litellm-openai"
            "HEADROOM_ANYLLM_PROVIDER=openai"
            # Chat completions are forwarded to the local supervisor runtime
            # (OpenAI-compatible, :8000) by litellm. The TARGET URL above is
            # used for passthrough/responses routes only.
            "OPENAI_BASE_URL=http://127.0.0.1:8000/v1"
            "OPENAI_API_KEY=not-needed"
            # Upstream routing. headroom reads the unprefixed TARGET names;
            # HEADROOM_{ANTHROPIC,OPENAI}_API_URL appear nowhere in the
            # package, so the proxy silently fell back to the public
            # api.anthropic.com / api.openai.com endpoints.
            "ANTHROPIC_TARGET_API_URL=${cfg.proxy.upstreamUrl}"
            "OPENAI_TARGET_API_URL=${cfg.proxy.upstreamUrl}"
            "HEADROOM_REGION=ca-central-1"
            "HEADROOM_REQUEST_TIMEOUT=300"
            "HEADROOM_MODE=token"
            # Learned output verbosity from `headroom learn --verbosity --apply`.
            # Shaping is off by default in headroom; this turns it on and the
            # proxy applies the learned level (or 2 when nothing is learned
            # yet) while HEADROOM_VERBOSITY_LEVEL is unset.
            "HEADROOM_OUTPUT_SHAPER=1"
            "HEADROOM_CODE_AWARE_ENABLED=1"
            "HEADROOM_SUBSCRIPTION_POLL_INTERVAL=300"
            "HEADROOM_COMPRESSION_MAX_WORKERS=4"
            "HEADROOM_LOSSLESS=1"
            "HEADROOM_NO_CCR_PROACTIVE_EXPANSION=1"
            "HEADROOM_BUDGET=10.0"
            "HEADROOM_BUDGET_PERIOD=daily"
            "HEADROOM_LOG_FILE=%h/.headroom/logs/proxy.log"
            "HEADROOM_LOG_MESSAGES=true"
            "HEADROOM_PROTECT_TOOL_RESULTS=bash,WebFetch"
            "HEADROOM_RPM=60"
            "HEADROOM_TPM=100000"
            "HEADROOM_EMBEDDING_SERVER=true"
            "HEADROOM_NO_MEMORY_TOOLS=1"
            "HEADROOM_NO_SUBSCRIPTION_TRACKING=1"
            "HEADROOM_MIN_EVIDENCE=1"
            # Telemetry off. The previous pair contradicted each other:
            # HEADROOM_TELEMETRY=on was live while HEADROOM_NO_TELEMETRY=1 was
            # not a variable headroom reads, so telemetry was in fact enabled.
            "HEADROOM_TELEMETRY=off"
            "HEADROOM_NO_CCR=1"
          ];
        };

        Install = {
          WantedBy = [ "default.target" ];
        };
      };
    })
  ];
}
