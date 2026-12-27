{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.desktopCommander;
  user = config.dotfiles.host.user or "ryjen";
  home = config.home.homeDirectory;
  userUid = config.users.users.${user}.uid or 1000;
  runtimeUid = toString userUid;
  deviceState = "${cfg.stateRoot}/device";
  configState = "${cfg.stateRoot}/config";
  legacyDeviceRoot = "${home}/.desktop-commander-device";
  serviceDeviceRoot = "${home}/.desktop-commander-device";
  serviceConfigRoot = "${home}/.claude-server-commander";
  logsPath = "${home}/.claude-server-commander-logs";
  runtimeRoot = "/run/user/${runtimeUid}/desktop-commander";
  sshAgentRuntime = "/run/user/${runtimeUid}/desktop-commander-ssh-agent";
  sshAgentSocket = "${sshAgentRuntime}/socket";
  serviceAgentSocket = "/run/desktop-commander-ssh-agent/socket";
  sshKnownHosts = pkgs.writeText "desktop-commander-ssh-known-hosts" ''
    github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
    github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
    github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=
  '';
  pythonWithPytest = pkgs.python312.withPackages (pythonPackages: [ pythonPackages.pytest ]);
  servicePath =
    lib.makeBinPath (
      [
        pkgs.bashInteractive
        pkgs.coreutils
        pkgs.findutils
        pkgs.gawk
        pkgs.git
        pkgs.gh
        pkgs.gnugrep
        pkgs.gnused
        pkgs.jq
        pkgs.nix
        pkgs.openssh
        pkgs.systemd
        pkgs.go_1_25
        pkgs.cargo
        pkgs.cosign
        pkgs.curl
        pkgs.fd
        pkgs.file
        pkgs.gcc
        pkgs.glab
        pkgs.gnumake
        pkgs.nodejs
        pkgs.openssl
        pkgs.pkg-config
        pkgs.ripgrep
        pkgs.rustc
        pkgs.tree
        pkgs.yq-go
        pythonWithPytest
      ]
      ++ cfg.extraPackages
    )
    # /run is private to the service; use explicitly supplied packages for tools.
    + ":${home}/.nix-profile/bin:${home}/.local/bin:/etc/profiles/per-user/${user}/bin:${cfg.npmPrefix}/bin";
  blockedCommands = [
    "mkfs"
    "format"
    "mount"
    "umount"
    "fdisk"
    "dd"
    "parted"
    "diskpart"
    "sudo"
    "su"
    "passwd"
    "adduser"
    "useradd"
    "usermod"
    "groupadd"
    "chsh"
    "visudo"
    "shutdown"
    "reboot"
    "halt"
    "poweroff"
    "init"
    "iptables"
    "firewall"
    "netsh"
    "sfc"
    "bcdedit"
    "reg"
    "net"
    "sc"
    "runas"
    "cipher"
    "takeown"
  ];
  managedPolicyJson = builtins.toJSON {
    allowedDirectories = [ cfg.projectRoot ];
    inherit blockedCommands;
    defaultShell = "${pkgs.bashInteractive}/bin/bash";
    telemetryEnabled = false;
  };
  activateState = pkgs.writeShellScript "desktop-commander-activate-state" ''
    set -euo pipefail
    umask 077
    managed_config=${lib.escapeShellArg "${configState}/config.json"}
    policy_json=${lib.escapeShellArg managedPolicyJson}
    for directory in ${lib.escapeShellArg cfg.stateRoot} ${lib.escapeShellArg deviceState} ${lib.escapeShellArg configState} ${lib.escapeShellArg logsPath}; do
      if [[ -L "$directory" || ( -e "$directory" && ! -d "$directory" ) ]] || \
        [[ "$(${pkgs.coreutils}/bin/realpath -m -- "$directory")" != "$directory" ]]; then
        echo "Desktop Commander managed state path is not a canonical directory" >&2
        exit 1
      fi
    done
    ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg cfg.stateRoot} ${lib.escapeShellArg deviceState} ${lib.escapeShellArg configState} ${lib.escapeShellArg logsPath}
    ${pkgs.coreutils}/bin/chmod 0700 ${lib.escapeShellArg cfg.stateRoot} ${lib.escapeShellArg deviceState} ${lib.escapeShellArg configState} ${lib.escapeShellArg logsPath}
    if [[ -L "$managed_config" || ( -e "$managed_config" && ! -f "$managed_config" ) ]]; then
      echo "Desktop Commander managed config must be a regular file" >&2
      exit 1
    fi
    next_config="$(${pkgs.coreutils}/bin/mktemp -p ${lib.escapeShellArg configState} .desktop-commander-config.XXXXXX)"
    cleanup_next_config() { ${pkgs.coreutils}/bin/rm -f -- "$next_config"; }
    trap cleanup_next_config EXIT
    if [[ -f "$managed_config" ]]; then
      ${pkgs.jq}/bin/jq -e -s 'length == 1 and (.[0] | type == "object")' "$managed_config" >/dev/null
      ${pkgs.jq}/bin/jq -s --argjson policy "$policy_json" '.[0] + $policy' "$managed_config" > "$next_config"
    else
      ${pkgs.jq}/bin/jq -n --argjson policy "$policy_json" '$policy' > "$next_config"
    fi
    ${pkgs.coreutils}/bin/chmod 0600 "$next_config"
    ${pkgs.python3}/bin/python3 ${lib.escapeShellArg cfg.migrationScript} ${lib.escapeShellArg "${legacyDeviceRoot}/device.json"} ${lib.escapeShellArg "${deviceState}/device.json"}
    ${pkgs.coreutils}/bin/mv -fT -- "$next_config" "$managed_config"
    trap - EXIT
  '';
  validatePaths = pkgs.writeShellScript "desktop-commander-validate-paths" ''
    set -euo pipefail
    project_root=${lib.escapeShellArg cfg.projectRoot}
    service_device_root=${lib.escapeShellArg serviceDeviceRoot}
    service_config_root=${lib.escapeShellArg serviceConfigRoot}
    logs_path=${lib.escapeShellArg logsPath}
    test -d "$project_root"
    test -f "$service_device_root/device.json"
    test -f "$service_config_root/config.json"
    test -d "$logs_path"
    ${pkgs.jq}/bin/jq -e --arg root "$project_root" \
      '.allowedDirectories == [$root] and (.blockedCommands | type == "array") and .telemetryEnabled == false' \
      "$service_config_root/config.json" >/dev/null
    ${pkgs.coreutils}/bin/test -S "${serviceAgentSocket}"
    ${lib.optionalString (cfg.repoExecutionSocketPath != null) ''
      ${pkgs.coreutils}/bin/test -S ${lib.escapeShellArg cfg.repoExecutionSocketPath}
    ''}
  '';
  setupAgentKey = pkgs.writeShellScript "desktop-commander-setup-agent-key" ''
    set -euo pipefail
    key_dir=${lib.escapeShellArg "${cfg.stateRoot}/ssh"}
    key=$key_dir/id_ed25519
    mkdir -p "$key_dir"
    chmod 0700 "$key_dir"
    if [[ ! -f "$key" ]]; then
      ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" \
        -C ${lib.escapeShellArg cfg.sshKeyComment} -f "$key"
    fi
    chmod 0600 "$key"
    if [[ ! -f "$key.pub" ]]; then
      ${pkgs.openssh}/bin/ssh-keygen -y -f "$key" > "$key.pub"
    fi
    chmod 0644 "$key.pub"
    rm -f -- ${lib.escapeShellArg sshAgentSocket}
  '';
  addAgentKey = pkgs.writeShellScript "desktop-commander-add-agent-key" ''
    set -euo pipefail
    for _ in $(${pkgs.coreutils}/bin/seq 1 50); do
      [[ -S ${lib.escapeShellArg sshAgentSocket} ]] && break
      ${pkgs.coreutils}/bin/sleep 0.1
    done
    [[ -S ${lib.escapeShellArg sshAgentSocket} ]]
    SSH_AUTH_SOCK=${lib.escapeShellArg sshAgentSocket} \
      ${pkgs.openssh}/bin/ssh-add -q ${lib.escapeShellArg "${cfg.stateRoot}/ssh/id_ed25519"}
  '';
in
{
  options.dotfiles.desktopCommander = {
    enable = lib.mkEnableOption "Desktop Commander remote user service";

    package = lib.mkOption {
      type = lib.types.package;
      default = null;
      description = "Pinned Desktop Commander executable package.";
    };

    migrationScript = lib.mkOption {
      type = lib.types.str;
      default = null;
      description = "Legacy device migration script.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Extra packages placed on the service PATH (for example Dubnium mode tools or the repo-task client).";
    };

    repoExecutionSocketPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional bounded repository-task execution socket mounted read-only into Desktop Commander.";
    };

    projectRoot = lib.mkOption {
      type = lib.types.str;
      default = "${home}/Projects";
      description = "Only project directory Desktop Commander may access.";
    };

    stateRoot = lib.mkOption {
      type = lib.types.str;
      default = "${home}/.local/state/dubnium/desktop-commander";
      description = "Managed device/config state root.";
    };

    npmPrefix = lib.mkOption {
      type = lib.types.str;
      default = "${home}/.local/share/npm";
      description = "npm global prefix whose bin directory is exposed to the service.";
    };

    sshKeyComment = lib.mkOption {
      type = lib.types.str;
      default = "desktop-commander@dubnium-temp";
      description = "Comment recorded on the dedicated SSH key.";
    };

    cpus = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2;
    };

    memory = lib.mkOption {
      type = lib.types.str;
      default = "2g";
    };

    pidsLimit = lib.mkOption {
      type = lib.types.ints.positive;
      default = 256;
    };

    tmpfsSize = lib.mkOption {
      type = lib.types.str;
      default = "256m";
    };

    restartSec = lib.mkOption {
      type = lib.types.str;
      default = "5s";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "dotfiles.desktopCommander requires Linux.";
      }
      {
        assertion = user != "root" && userUid != 0;
        message = "dotfiles.desktopCommander must not run as root.";
      }
      {
        assertion = cfg.package != null;
        message = "dotfiles.desktopCommander.package must be set when enabled.";
      }
      {
        assertion = cfg.migrationScript != null;
        message = "dotfiles.desktopCommander.migrationScript must be set when enabled.";
      }
      {
        assertion = lib.hasPrefix "/" cfg.projectRoot && lib.hasPrefix "/" cfg.stateRoot;
        message = "Desktop Commander projectRoot/stateRoot must be absolute.";
      }
      {
        assertion = lib.hasPrefix "${home}/" cfg.projectRoot && lib.hasPrefix "${home}/" cfg.stateRoot;
        message = "Desktop Commander projectRoot/stateRoot must remain beneath the user home.";
      }
      {
        assertion =
          cfg.projectRoot != cfg.stateRoot && !(lib.hasPrefix "${cfg.stateRoot}/" cfg.projectRoot);
        message = "Desktop Commander projectRoot and stateRoot must be disjoint.";
      }
      {
        assertion =
          cfg.repoExecutionSocketPath == null
          || (
            lib.hasPrefix "/" cfg.repoExecutionSocketPath
            && lib.hasPrefix "/run/dubnium-repo-execution" cfg.repoExecutionSocketPath
          );
        message = "Desktop Commander repoExecutionSocketPath must be under /run/dubnium-repo-execution.";
      }
    ];

    home.activation.activateDesktopCommander = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${activateState}
    '';

    systemd.user.services.desktop-commander-ssh-agent = {
      Unit = {
        Description = "Desktop Commander dedicated SSH agent";
      };

      Service = {
        ExecStartPre = setupAgentKey;
        ExecStart = "${pkgs.openssh}/bin/ssh-agent -D -a ${lib.escapeShellArg sshAgentSocket}";
        ExecStartPost = addAgentKey;
        Environment = [ "PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.openssh ]}" ];
        RuntimeDirectory = "desktop-commander-ssh-agent";
        RuntimeDirectoryMode = "0700";
        RuntimeDirectoryPreserve = "yes";
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        PrivateNetwork = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        ReadWritePaths = [ cfg.stateRoot ];
        InaccessiblePaths = [ "${home}/.ssh" ];
        RestrictAddressFamilies = [ "AF_UNIX" ];
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        CapabilityBoundingSet = "";
        AmbientCapabilities = "";
        SystemCallArchitectures = "native";
        RestrictSUIDSGID = true;
        TasksMax = 32;
        MemoryMax = "64M";
        MemorySwapMax = 0;
        CPUQuota = "25%";
        UMask = "0077";
        Restart = "on-failure";
        RestartSec = "5s";
      };

      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.services.desktop-commander = {
      Unit = {
        Description = "Desktop Commander remote user service";
        After = [
          "network-online.target"
          "desktop-commander-ssh-agent.service"
        ]
        ++ lib.optional (cfg.repoExecutionSocketPath != null) "dubnium-repo-execution.socket";
        Wants = [
          "network-online.target"
          "desktop-commander-ssh-agent.service"
        ]
        ++ lib.optional (cfg.repoExecutionSocketPath != null) "dubnium-repo-execution.socket";
      };

      Service = {
        ExecStartPre = validatePaths;
        Environment = [
          "PATH=${servicePath}"
          "HOME=${home}"
          "SHELL=${pkgs.bashInteractive}/bin/bash"
          "DUBNIUM_DESKTOP_COMMANDER_MANAGED_PATH=1"
          "XDG_CONFIG_HOME=${serviceConfigRoot}"
          "XDG_RUNTIME_DIR=/run/desktop-commander"
          "TMPDIR=/tmp"
          "GOCACHE=/tmp/go-cache"
          "GOMODCACHE=/tmp/go-mod-cache"
          "GOTMPDIR=${runtimeRoot}/go-tmp"
          "GIT_SSH_COMMAND=ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=${sshKnownHosts}"
          "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
          "NODE_EXTRA_CA_CERTS=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
          "SSH_AUTH_SOCK=${serviceAgentSocket}"
        ];
        Type = "simple";
        ExecStart = "${cfg.package}/bin/desktop-commander remote";
        Restart = "on-failure";
        RestartSec = cfg.restartSec;
        RuntimeDirectory = "desktop-commander";
        RuntimeDirectoryMode = "0700";
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = false;
        ProtectSystem = "strict";
        ProtectHome = "tmpfs";
        ReadOnlyPaths = [ "/" ];
        BindPaths = [
          "${cfg.projectRoot}:${cfg.projectRoot}"
          "${deviceState}:${serviceDeviceRoot}"
          "${configState}:${serviceConfigRoot}"
          "${logsPath}:${logsPath}"
        ];
        BindReadOnlyPaths = [
          "${home}/.nix-profile/bin"
          "${home}/.local/bin"
          "${cfg.npmPrefix}/bin"
          "${sshAgentSocket}:${serviceAgentSocket}"
        ]
        ++ lib.optional (cfg.repoExecutionSocketPath != null) cfg.repoExecutionSocketPath;
        ReadWritePaths = [
          cfg.projectRoot
          serviceDeviceRoot
          serviceConfigRoot
          logsPath
        ];
        InaccessiblePaths = [
          "-${home}/.ssh"
          "-/nix/var/nix/daemon-socket/socket"
        ];
        TemporaryFileSystem = [
          "/run:rw,nosuid,nodev,size=16M,mode=0755"
          "${runtimeRoot}:rw,nosuid,nodev,size=16M,mode=0700"
          "${runtimeRoot}/go-tmp:rw,nosuid,nodev,size=256M,mode=0700"
          "/tmp:rw,noexec,nosuid,nodev,size=${cfg.tmpfsSize},mode=0700"
        ];
        CapabilityBoundingSet = "";
        AmbientCapabilities = "";
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        IPAddressDeny = [ "localhost" ];
        LockPersonality = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        UMask = "0077";
        MemoryMax = cfg.memory;
        MemorySwapMax = 0;
        TasksMax = cfg.pidsLimit;
        CPUQuota = "${toString (cfg.cpus * 100)}%";
        CPUWeight = "1000";
        IOWeight = "1000";
      };

      Install.WantedBy = [ "default.target" ];
    };
  };
}
