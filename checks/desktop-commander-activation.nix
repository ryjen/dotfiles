{
  pkgs,
  home-manager,
}:
let
  fixtureHome = "/build/dc-activation-fixture";
  fakePackage = pkgs.writeShellScriptBin "desktop-commander" "exit 0";
  fakeMigration = pkgs.writeText "desktop-commander-migration-fixture.py" ''
    import pathlib
    import sys

    source, target = map(pathlib.Path, sys.argv[1:])
    assert source == pathlib.Path("${fixtureHome}/.desktop-commander-device/device.json")
    assert target.name == "device.json"
    assert target.parent.is_dir()
    (target.parent / "migration-probe").write_text("called")
  '';
  inherit
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../modules/home/desktop-commander.nix
        {
          home = {
            username = "dc-activation-fixture";
            homeDirectory = fixtureHome;
            stateVersion = "25.05";
          };
          dotfiles.desktopCommander = {
            enable = true;
            package = fakePackage;
            migrationScript = "${fakeMigration}";
          };
        }
      ];
    })
    config
    ;
  service = config.systemd.user.services.desktop-commander.Service;
  pathEnvironment = builtins.filter (entry: pkgs.lib.hasPrefix "PATH=" entry) service.Environment;
  pathEntries = pkgs.lib.splitString ":" (
    pkgs.lib.removePrefix "PATH=" (builtins.head pathEnvironment)
  );
  activate = pkgs.writeShellScript "desktop-commander-activation-fixture" ''
    run() { "$@"; }
    ${config.home.activation.activateDesktopCommander.data}
  '';
in
assert builtins.length pathEnvironment == 1;
assert !(builtins.elem "/run/current-system/sw/bin" pathEntries);
assert builtins.elem "/run:rw,nosuid,nodev,size=16M,mode=0755" service.TemporaryFileSystem;
pkgs.runCommand "check-desktop-commander-activation"
  {
    nativeBuildInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
  }
  ''
    mkdir -p "${fixtureHome}"
    state="${fixtureHome}/.local/state/dubnium/desktop-commander"
    managed="$state/config/config.json"

    ${activate}
    test "$(stat -c %a "$managed")" = 600
    test "$(cat "$state/device/migration-probe")" = called
    test ! -e "$state/device/device.json"
    jq -e '.allowedDirectories == ["${fixtureHome}/Projects"] and .telemetryEnabled == false' "$managed"

    printf '%s\n' '{"sessionFixture":"retain","unrelated":{"value":1},"allowedDirectories":["wrong"],"telemetryEnabled":true}' > "$managed"
    ${activate}
    jq -e '.sessionFixture == "retain" and .unrelated.value == 1 and .allowedDirectories == ["${fixtureHome}/Projects"] and .telemetryEnabled == false' "$managed"
    test "$(stat -c %a "$managed")" = 600

    printf '%s\n' 'invalid-json' > "$managed"
    if ${activate}; then
      echo "activation accepted invalid existing JSON" >&2
      exit 1
    fi
    test "$(cat "$managed")" = invalid-json

    mv "$managed" "$state/config/sentinel"
    ln -s "$state/config/sentinel" "$managed"
    if ${activate}; then
      echo "activation accepted a symlink config" >&2
      exit 1
    fi
    test -L "$managed"
    test "$(cat "$state/config/sentinel")" = invalid-json
    touch "$out"
  ''
