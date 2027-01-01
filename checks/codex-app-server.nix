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
            dotfiles = {
              host.userSystemd.enable = userSystemd;
              npm = {
                enable = true;
                prefix = "${fakeCodex}";
              };
              codexAppServer = {
                inherit enable remoteControl autoStart;
              };
            };
          };
        })
      ];
    }).config;
  disabled = evaluate { };
  manualConfig = evaluate { enable = true; };
  remoteConfig = evaluate {
    enable = true;
    remoteControl = true;
    autoStart = true;
  };
  manual = manualConfig.systemd.user.services.codex-app-server;
  remote = remoteConfig.systemd.user.services.codex-app-server;
  manualUnit = manualConfig.xdg.configFile."systemd/user/codex-app-server.service".source;
  remoteUnit = remoteConfig.xdg.configFile."systemd/user/codex-app-server.service".source;
  unsupported = evaluate {
    enable = true;
    userSystemd = false;
  };
  dubnium = self.homeConfigurations."ryjen@dubnium".config;
in
assert !builtins.hasAttr "codex-app-server" disabled.systemd.user.services;
assert manual.Install.WantedBy == [ ];
assert remote.Install.WantedBy == [ "default.target" ];
assert manual.Unit.ConditionFileIsExecutable == "${fakeCodex}/bin/codex";
assert manual.Service.Restart == "on-failure";
assert builtins.length manual.Service.ExecStart == 1;
assert builtins.length remote.Service.ExecStart == 1;
# Home Manager rejects invalid configuration before exposing its config.
assert !(builtins.tryEval unsupported.home.username).success;
assert dubnium.dotfiles.codexAppServer.enable;
assert dubnium.dotfiles.codexAppServer.remoteControl;
assert dubnium.dotfiles.codexAppServer.autoStart;
pkgs.runCommand "check-codex-app-server" { nativeBuildInputs = [ pkgs.systemd ]; } ''
  # Parse the actual Home Manager output, treating warnings on the unit as errors.
  export XDG_RUNTIME_DIR="$TMPDIR/runtime"
  mkdir -m 700 "$XDG_RUNTIME_DIR"
  for unit in ${manualUnit} ${remoteUnit}; do
    SYSTEMD_UNIT_PATH="$(dirname "$unit"):${pkgs.systemd}/lib/systemd/user" \
      systemd-analyze --user --man=no --recursive-errors=no verify "$unit"
  done

  # Prove the parser rejects the original ignored directive.
  mkdir invalid
  sed 's/ConditionFileIsExecutable=/ConditionPathIsExecutable=/' ${manualUnit} > invalid/codex-app-server.service
  if SYSTEMD_UNIT_PATH="$PWD/invalid:${pkgs.systemd}/lib/systemd/user" \
    systemd-analyze --user --man=no --recursive-errors=no verify "$PWD/invalid/codex-app-server.service" > invalid.log 2>&1; then
    echo "systemd unexpectedly accepted the invalid condition" >&2
    exit 1
  fi
  grep -F "ConditionPathIsExecutable" invalid.log

  test "$(${builtins.head manual.Service.ExecStart})" = "$(printf '%s\n' 1 app-server --listen unix://)"
  test "$(${builtins.head remote.Service.ExecStart})" = "$(printf '%s\n' 0 app-server --listen unix:// --remote-control)"
  touch "$out"
''
