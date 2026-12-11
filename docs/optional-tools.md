# Optional Home Manager tools

Optional tools are disabled by default and can be enabled from a Home Manager profile.

## Grimblast

Install the Hyprland-native Grimblast screenshot helper with:

```nix
dotfiles.grimblast.enable = true;
```

The module installs `pkgs.grimblast` into the user environment.

## Steam

Install the Steam game client with:

```nix
dotfiles.steam.enable = true;
```

The Dubnium workstation profile enables this by default. The module installs
`pkgs.steam` into the user environment and nothing else: it does not declare the
NixOS `programs.steam` module, so `protontricks`, a gamescope session, and
`localNetworkGameTransfers` remain unavailable. Add those through the system
layer if they are needed.

## Unreal Editor

Unreal Editor support is intentionally disabled by default. Enable the launcher,
installer helper, and desktop entry with:

```nix
dotfiles.unreal.enable = true;
```

The Unreal Engine payload itself is not committed to dotfiles or copied into the
Nix store. Epic's Linux installed builds require an authenticated Epic Games
download. After enabling the module, download the Linux installed-build ZIP from
Epic and install it with:

```bash
unreal-install ~/Downloads/Linux_Unreal_Engine_5.8.zip
```

The portable engine default is `$XDG_DATA_HOME/unreal-engine`. Choose another
absolute path when the engine should live on a larger native Linux filesystem:

```nix
dotfiles.unreal = {
  enable = true;
  engineRoot = "/data/unreal/5.8";
  cacheRoot = "/data/cache/unreal-engine";
};
```

Prefer a native Linux filesystem for `engineRoot`. A Linux Unreal installation
contains executable toolchains and expects normal POSIX path, permission,
symlink, and case semantics. Direct NTFS/exFAT/VFAT/CIFS engine and build trees
should therefore be treated as compatibility configurations rather than the
portable default.

### Dubnium isotope-backed storage

Dubnium can keep the large engine, projects, and toolchains physically on the
`/mnt/isotope` drive while exposing them to Unreal through a native ext4
filesystem image:

```text
/mnt/isotope/Unreal/unreal.ext4
             |
             | loop-mounted ext4
             v
/srv/unreal/
├── Engine/
├── Projects/
└── Toolchains/
```

The NixOS storage support is also disabled by default. When dotfiles is consumed
as a flake input, import the exported module into the host's NixOS module list:

```nix
dotfiles.nixosModules.unreal-storage
```

Importing the module alone has no runtime effect. Enable its mount contract
explicitly:

```nix
dubnium.unreal.storage.enable = true;
```

Enabling the module does **not** create or format an image. It adds the guarded
`unreal-storage-init` helper and an ext4 loop mount at `/srv/unreal` using
`loop,noatime,nodev,nosuid,nofail,x-systemd.automount`. The mount declares
`/mnt/isotope` as a dependency path; NixOS resolves whichever configured
filesystem is responsible for that path before attempting the loop mount.

After switching to the configuration, explicitly create an image of the desired
logical capacity:

```bash
sudo unreal-storage-init 500G
```

The initializer:

- refuses to run unless `/mnt/isotope` is an actual mounted filesystem, avoiding
  accidental creation of a huge image on the root filesystem;
- refuses to replace an existing image and uses a no-clobber creation step to
  protect against a concurrent path appearing after the initial check;
- validates that the resolved image parent remains beneath the resolved backing
  mount before creating the image;
- creates and formats only `/mnt/isotope/Unreal/unreal.ext4`;
- rejects a requested logical size larger than the backing filesystem's
  pre-creation available space;
- temporarily loop-mounts the new ext4 filesystem with `nodev,nosuid` to
  establish user ownership and the `Engine`, `Projects`, and `Toolchains`
  directories;
- removes a newly created image if initialization fails and the temporary mount
  can be safely unmounted, but preserves the image if emergency unmount fails;
- warns when the backing filesystem is `ntfs3` without its `sparse` mount option;
- reports the image's actual allocated size with `du` after initialization.

`500G` is only an example. Choose the logical upper bound appropriate for the
isotope drive. With backing-filesystem sparse-file support, physical allocation
can grow as ext4 data is written rather than consuming the complete logical size
immediately. A sparse image is not a capacity boundary for the backing drive:
keep free-space headroom on `/mnt/isotope` and monitor it so the host filesystem
cannot fill while ext4 still believes it has writable blocks.

The Dubnium Home Manager profile selects:

```nix
dotfiles.unreal.engineRoot = "/srv/unreal/Engine/5.8";
```

but does not enable either Unreal or its storage. This keeps the normal machine
configuration unchanged until both features are deliberately selected.

Keep the hot Zen/DDC cache on native system storage by default:

```text
$XDG_CACHE_HOME/unreal-engine/zen
```

The authenticated Epic ZIP and other inert downloads can live directly under
`/mnt/isotope/Unreal/` without requiring POSIX execution semantics.

The Unreal installer refuses to replace an existing engine and validates that
the archive contains `Engine/Binaries/Linux/UnrealEditor` before publishing the
staged directory.

Launch the editor from the desktop entry or with:

```bash
unreal-editor
```

The launcher exports `UE_ROOT` and runs the external Epic binary through the
free `steam-run` FHS runtime, providing NixOS compatibility without making the
engine payload or Steam client part of the system closure.

Epic's Installed Build deployment model is intentionally compatible with a
read-only engine distribution. The wrapper therefore keeps Zen/DDC mutation in
a separate writable cache root. The engine directory can be treated as
immutable after installation as long as workflows that intentionally modify the
engine are handled separately.

The important write boundaries are:

- Projects must stay writable. Unreal writes project content and configuration,
  plus generated `Saved`, `Intermediate`, `Binaries`, shader, cooking, autosave,
  and log state.
- Engine-level plugin installation writes under `Engine/Plugins` and therefore
  conflicts with a sealed read-only engine tree. Prefer project-local plugins
  under `<Project>/Plugins` when possible, or deliberately unseal/install/reseal
  an engine version.
- C++ development requires Epic's supported Linux clang/native toolchain in
  addition to this editor wrapper. `SetupToolchain.sh` is a separate setup step
  and may need writable engine/toolchain storage while it runs.
- Fab project content can be imported into a writable project. Fab's documented
  launcher-based `Install to Engine` plugin workflow is Windows/macOS-oriented,
  so Linux engine-plugin installation is less integrated.
- Engine updates are deliberately side-by-side/manual: download a new installed
  build and point `engineRoot` at it rather than mutating an existing version in
  place.

## OpenWork

Install the OpenWork desktop application with:

```nix
dotfiles.openwork.enable = true;
```

The module installs a fixed OpenWork AppImage version through a Nix derivation.
The version, upstream release URL, and content hash are committed under
`packages/openwork.nix`; upgrades therefore require an explicit dotfiles change
and rebuild rather than a network-backed first launch.

OpenWork runs in a Bubblewrap sandbox by default. Its private home is persisted
under `$XDG_DATA_HOME/openwork-sandbox/home`; the real home directory, `/root`,
`/mnt`, `/media`, temporary files, system secret directories, and unrelated
user-session sockets are hidden. The host environment is cleared before launch,
so shell API tokens and other inherited credentials are not exposed.

The wrapper masks `/run` and selectively restores only the NixOS graphics driver
paths and runtime sockets OpenWork explicitly needs. It exposes Wayland, GPU
acceleration, PipeWire/PulseAudio when present, networking, and a filtered D-Bus
connection limited to desktop portals and notifications. SSH-agent access is
disabled by default.

No project directory is exposed unless it is explicitly declared:

```nix
dotfiles.openwork.sandbox = {
  workspacePaths = [
    "${config.home.homeDirectory}/Projects"
  ];
  allowNetwork = true;
  allowSshAgent = false;
};
```

Workspace paths must be beneath the user's home directory and are mounted
read-write at the same path inside the sandbox. Disable the sandbox only for
troubleshooting with `dotfiles.openwork.sandbox.enable = false`.

The module also installs a desktop entry and registers it as the default handler
for `openwork://` links.

## Open WebUI (isolated user service)

Enable a portable Open WebUI frontend from a Home Manager user profile:

```nix
dotfiles.openWebUI.enable = true;
```

The module is **off by default**. It builds a version-pinned OCI image from
Nixpkgs' Open WebUI package, loads it into dedicated rootless Podman storage
and uses user systemd socket activation for a loopback-only browser at
`http://127.0.0.1:3000`. The container has `--network=none` and no published
ports. A dedicated read-only-mounted Unix gateway socket forwards to the
**host-local Dubnium Supervisor Gateway** on TCP port `8080`. Open WebUI is
configured to request the `/v1` API with the logical `supervisor` model, but
the socket restricts the destination, **not HTTP paths or permissions**;
Supervisor must independently enforce authentication and authorization.
Within the isolated container, Open WebUI
connects to `http://127.0.0.1:8080/v1` (a Unix-socket-backed proxy), while
its own web server listens on internal port `8081`; the host browser still
uses `http://127.0.0.1:3000`. The raw model backend, home/project trees,
Podman management socket, SSH credentials and remote model APIs are not
mounted into the container. The GUI may hold untrusted chat/account state,
but Dubnium owns run context, model routing and effect authorization.

**No model downloads:** the service defaults to `OFFLINE_MODE=True`,
`HF_HUB_OFFLINE=1`, disables embedding/reranker/Whisper automatic updates,
disables Ollama and direct connections, and bypasses Open WebUI embedding/
retrieval. Rootless Podman's `--network=none` independently prevents general
container egress. The WebUI itself does not fetch or run inference models;
all text inference goes to the existing Dubnium Supervisor. Open WebUI native
semantic RAG/document search will not work without a separately reviewed,
pre-provisioned embedding path. Project context retrieval should be owned by
Dubnium instead. The OCI application **package** and its Nix dependencies
must still be built/downloaded by the Nix build system; that is not a runtime
model download.

Persistent data, a locally generated signing key and separate Podman image
storage live in `~/.local/state/dotfiles/open-webui`, outside Git and the
Nix store. The application requests 2 GiB memory / 2 CPU / 256 PID limits through
rootless systemd-managed cgroup v2; first-start validation rejects unsupported
cgroup configurations, and physical enforcement remains a runtime qualification
gate. No public or tailnet ingress is created.

One-time bootstrap: set `dotfiles.openWebUI.bootstrapSignup = true` only long
enough to establish the first local administrator, then restore `false` and
re-apply Home Manager. Normal signup is disabled. Review the pinned
Open WebUI license/branding terms before installation.

**Ownership gate:** Dubnium issue [#249](https://github.com/ryjen/dubnium/issues/249)
and draft [PR #1613](https://github.com/ryjen/dubnium/pull/1613)
already contain a NixOS-managed Podman implementation. They must not be
activated alongside this Home Manager candidate. The two implementations
are alternatives until independently reviewed and a single owner is chosen;
do not treat this source-only work as cutover or prior runtime qualification.

**Before activation:** verify the built OCI image, rootless Podman mount and
network restrictions, socket restarts and Supervisor chat SSE, first-admin
signing-key persistence, negative host-network/credential probes, disk
headroom and rollback. This module requires the Supervisor Gateway on the
**same host**. A laptop-to-Dubnium connection needs a separately reviewed,
private authenticated transport rather than changing the container network
mode to host/slirp.

Do not activate the module with `home-manager switch` until those
prerequisites and the single-owner decision have been met.

## Codex desktop (ChatGPT Linux preview)

OpenAI's Linux desktop preview combines ChatGPT, Work and Codex into the
`chatgpt` application. It is not the Codex CLI. On NixOS, this repo backports
the Linux package recipe from Nixpkgs master because the pinned
`nixos-26.05` channel still contains the Darwin-only `chatgpt` package.

The shared module is opt-in:

```nix
dotfiles.codexDesktop.enable = true;
```

Dubnium enables it by default with `lib.mkDefault true`; another profile can
override it. The application appears as **Codex Desktop** in the desktop launcher
(`SUPER+R`), using a distinct XDG entry managed by Home Manager. The existing ChatGPT Chromium app remains available separately. Launch it from a terminal using
`chatgpt`. It is not started at login, and the separately managed Codex CLI
is left untouched.

The package is a tracked snapshot of Nixpkgs's Linux implementation under
`packages/chatgpt-linux/`. It extracts OpenAI's **official versioned Linux
.deb**, validates a fixed SHA-256 via `fetchurl`, and patches/wraps its native
runtime for NixOS. No third-party redistributed desktop binaries, mutable
`latest` download URLs, activation-time downloads or APT install scripts are
used. The proprietary app still has the normal privileges of the user running
it and may access any workspace the user grants it.

To qualify after a package update:

1. Review the Nixpkgs package changes, upstream binary version, source URL,
   and corresponding fixed-output hash. Update source pins together.
2. Run `nix flake check --no-build` and
   `nix build .#homeConfigurations."ryjen@dubnium".activationPackage` on an
   authorized Nix host.
3. Apply the reviewed dotfiles configuration through the usual
   `dubctl apply` process. From a Hyprland session open **Codex Desktop** through
   `SUPER+R`, verify sign-in, Codex workspace opening, file access, and
   quit/relaunch; investigate crashes and portal/keyring errors.
4. When Linux packaging reaches the pinned Nixpkgs channel, replace the local
   snapshot with `pkgs.chatgpt` and remove the vendored recipe.

The first build downloads a large upstream binary and requires disk/cache
headroom. Neither a successful evaluation nor CI alone proves that desktop
authentication, Wayland, and Codex workflows function on the physical host.

## Headless Codex app-server

The Linux-only Home Manager module uses the existing npm-owned Codex CLI, not
the desktop application's bundled runtime. It does not install or update Codex,
bootstrap a second daemon package, require a GUI, or expose a TCP listener.

```nix
dotfiles.codexAppServer = {
  enable = true;
  remoteControl = true;
  autoStart = false;
};
```

The shared module is disabled by default. The Dubnium profile selects the
service and remote-control startup mode, but does not start it automatically.
The remoteControl option requests remote control at startup; managed upstream
requirements still apply. When false, the module explicitly requests disabled
startup rather than restoring persisted remote enrollment. This uses the upstream daemon's internal
startup marker, not an authorization boundary: local clients can still request
remote-control changes through the app-server protocol.

Before starting, check the installed CLI supports the app-server Unix transport
and remote-control startup mode. The remote-control flag is hidden in upstream
CLI help; its presence in help is not a compatibility test. Reconcile any
missing npm installation through the existing explicit configctl npm-globals
flow; do not install a second Codex.

Choose exactly one lifecycle owner per Codex home. An already-running upstream
managed daemon can provide remote access without this service. Do not start
the systemd service while the upstream daemon owns the canonical socket.
For an intentional handoff, first finish active turns and quit desktop clients
that may restart or use the daemon. Inspect the existing listener and upstream
daemon state before stopping it:

```sh
systemctl --user stop codex-app-server.service
ss -xlpn | grep -F app-server-control.sock
codex app-server daemon version
```

Only after confirming the owner and that stopping it is safe, use
`codex app-server daemon stop` for the upstream managed daemon. Recheck the
listener before starting the systemd service. Do not unlink the socket, kill
unrelated Codex processes, or automate takeover. The upstream daemon and
systemd service must not run concurrently for the same Codex home.

If a collision caused the systemd start limit to be hit, resolve ownership
first, then run `systemctl --user reset-failed codex-app-server.service`.

```sh
codex --version
codex app-server --help
systemctl --user start codex-app-server.service
systemctl --user status codex-app-server.service
journalctl --user -u codex-app-server.service -n 50
```

The service uses the canonical Unix socket under the active Codex home. The
npm executable must already exist; the systemd `ConditionFileIsExecutable`
check skips startup if it is missing or not executable.
The startup override is version-sensitive; verify disabled startup with a
previously enrolled account before treating the local-only mode as qualified.
Authentication and remote enrollment remain explicit user operations.
Use existing Codex account sign-in and verify remote device discovery/pairing
from the mobile client; do not assume a successful systemd start proves either.
Do not run `codex remote-control start` or `daemon bootstrap` to pair this
service, since those can launch a separately managed daemon.

Set `autoStart = true` only after live qualification to start with the user
manager. Persistence after logout or at boot without login depends on the
host's user-manager/linger policy; the module does not modify it. Stop or
restart can interrupt active turns. The per-service task limit is 512
(processes and threads); revisit it if legitimate builds exhaust it.

This is a personal developer service running with the normal user privileges,
not a sandbox, runner, or authorization boundary. Review existing Codex
configuration, account access, tool permissions and inherited user-manager
environment before enabling remote control. It does not grant access through
any other execution boundary or change host security policy.

Rollback: stop the unit with `systemctl --user stop codex-app-server.service`,
disable the module or remote-control option as appropriate, and apply the
reviewed configuration. To return to the existing upstream-managed daemon,
confirm the socket is no longer in use, then run `codex app-server daemon start`
with its existing saved preferences. Preserve existing Codex auth, sessions
and state.
