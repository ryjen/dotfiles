{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.codexAppServer;
  npmBin = "${config.dotfiles.npm.prefix}/bin";
  codexExecutable = "${npmBin}/codex";
  launcher = pkgs.writeShellScript "codex-app-server" ''
    # Upstream resolves persisted enrollment unless startup mode is explicit.
    # Match the daemon's disabled-start marker when remote control is off.
    export CODEX_INTERNAL_APP_SERVER_REMOTE_CONTROL_DISABLED=${if cfg.remoteControl then "0" else "1"}
    exec ${lib.escapeShellArg codexExecutable} app-server --listen unix:// ${lib.optionalString cfg.remoteControl "--remote-control"}
  '';
in
{
  options.dotfiles.codexAppServer = {
    enable = lib.mkEnableOption "headless Codex app-server user service";
    remoteControl = lib.mkEnableOption "Codex remote control on app-server startup";
    autoStart = lib.mkEnableOption "starting Codex app-server with the systemd user manager";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "dotfiles.codexAppServer requires Linux";
      }
      {
        assertion = config.dotfiles.host.userSystemd.enable;
        message = "dotfiles.codexAppServer requires Home Manager user systemd support";
      }
      {
        assertion = config.dotfiles.npm.enable;
        message = "dotfiles.codexAppServer requires the existing npm global tooling environment";
      }
    ];

    systemd.user.services.codex-app-server = {
      Unit = {
        Description = "Headless Codex app-server";
        ConditionPathIsExecutable = codexExecutable;
        # Bound crash-loop retries, including unsupported CLI versions.
        StartLimitIntervalSec = "60s";
        StartLimitBurst = 3;
      };

      Service = {
        Type = "simple";
        ExecStart = "${launcher}";
        WorkingDirectory = "%h";
        Environment = [
          "PATH=${lib.makeBinPath [ pkgs.nodejs ]}:${npmBin}:%h/.local/bin:/etc/profiles/per-user/%u/bin:%h/.nix-profile/bin:/run/current-system/sw/bin"
        ];
        UMask = "0077";
        Restart = "on-failure";
        RestartSec = "5s";
        # Contain runaway child creation within the service, not the user slice.
        TasksMax = 512;
        TimeoutStopSec = "90s";
      };

      Install.WantedBy = lib.optional cfg.autoStart "default.target";
    };
  };
}
