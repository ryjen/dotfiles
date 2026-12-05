{
  pkgs,
  home-manager,
  self,
}:
let
  fakeCodex = pkgs.writeShellScriptBin "codex" ''
    printf '%s\n' "$CODEX_INTERNAL_APP_SERVER_REMOTE_CONTROL_DISABLED" "$@"
  '';
  evaluate =
    {
      enable ? false,
      remoteControl ? false,
      autoStart ? false,
      userSystemd ? true,
    }:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../modules/home/codex-app-server.nix
        ../modules/home/npm.nix
        ({ lib, ... }: {
          options.dotfiles.host.userSystemd.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
          };
          config = {
            home = {
              username = "codex-test";
              homeDirectory = "/home/codex-test";
              stateVersion = "25.05";
            };
            dotfiles.host.userSystemd.enable = userSystemd;
            dotfiles.npm = {
              enable = true;
              prefix = "${fakeCodex}";
            };
            dotfiles.codexAppServer = {
              inherit enable remoteControl autoStart;
            };
          };
        })
      ];
    }).config;
  disabled = evaluate { };
  manual = (evaluate { enable = true; }).systemd.user.services.codex-app-server;
  remote =
    (evaluate {
      enable = true;
      remoteControl = true;
      autoStart = true;
    }).systemd.user.services.codex-app-server;
  unsupported = evaluate {
    enable = true;
    userSystemd = false;
  };
  dubnium = self.homeConfigurations."ryjen@dubnium".config;
in
assert !builtins.hasAttr "codex-app-server" disabled.systemd.user.services;
assert manual.Install.WantedBy == [ ];
assert remote.Install.WantedBy == [ "default.target" ];
assert manual.Unit.ConditionPathIsExecutable == "${fakeCodex}/bin/codex";
assert manual.Service.Restart == "on-failure";
assert builtins.length manual.Service.ExecStart == 1;
assert builtins.length remote.Service.ExecStart == 1;
# Home Manager rejects invalid configuration before exposing its config.
assert !(builtins.tryEval unsupported.home.username).success;
assert dubnium.dotfiles.codexAppServer.enable;
assert dubnium.dotfiles.codexAppServer.remoteControl;
assert !dubnium.dotfiles.codexAppServer.autoStart;
pkgs.runCommand "check-codex-app-server" { } ''
  test "$(${builtins.head manual.Service.ExecStart})" = "$(printf '%s\n' 1 app-server --listen unix://)"
  test "$(${builtins.head remote.Service.ExecStart})" = "$(printf '%s\n' 0 app-server --listen unix:// --remote-control)"
  touch "$out"
''
