{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.opencode.server;
in
{
  options.dotfiles.opencode.server = {
    enable = lib.mkEnableOption "the OpenCode HTTP server as a systemd user service";
    package = lib.mkPackageOption pkgs "opencode" { };
    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which the OpenCode server listens.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 4096;
      description = "TCP port on which the OpenCode server listens.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux && config.dotfiles.host.userSystemd.enable;
        message = "dotfiles.opencode.server requires Linux user systemd support";
      }
    ];

    systemd.user.services.opencode-serve = {
      Unit = {
        Description = "OpenCode server";
        After = [ "network-online.target" ];
      };
      Service = {
        ExecStart = "${lib.getExe cfg.package} serve --hostname ${lib.escapeShellArg cfg.host} --port ${toString cfg.port}";
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
