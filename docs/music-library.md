# Managed music library

The managed music workflow separates metadata ownership from playback state:

```text
beets -> tagged files -> MPD -> Euphonica
                         \-> MPRIS

mpv remains available for ad-hoc media and video only.
```

## Ownership

- **beets** is the canonical metadata and library-management authority.
- **MPD** owns its derived tag cache, current queue, playback state, and stored playlists.
- **Euphonica** is the single interactive managed-music UI for browsing, queueing, searching, and playlists.
- **mpv** remains the general-purpose player for video, URLs, and files outside the managed collection.

Do not use MPD/Euphonica as a tag-writing authority. Metadata changes continue to flow through beets and the tagged files.

## Declarative configuration

Enable the base music tooling and the MPD backend:

```nix
dotfiles.music = {
  enable = true;
  musicDirectory = "/path/to/Music";
  mpd.enable = true;
};
```

The Dubnium profile enables this against `/mnt/isotope/Music`.

The module configures:

- MPD as a Home Manager user service;
- loopback-only MPD control on `127.0.0.1:6600`;
- zeroconf disabled by default;
- PipeWire output and ReplayGain auto mode;
- MPD filesystem auto-update;
- `mpd-mpris` for existing MPRIS consumers;
- `euphonica` as the GTK4 library/queue/playlist UI;
- a single **Music Library** desktop entry for the normal application launcher;
- `$XDG_DATA_HOME/mpd/playlists` as the persisted playlist directory.

There is intentionally no separate `Music Window` or mpv-backed managed-music launcher.

## Music Library / Euphonica

Open **Music Library** from the normal launcher. Euphonica connects to the
existing local MPD service. Browse, search, queue tracks and manage stored
playlists from the graphical client.

MPD owns persisted playlists, including beets-generated M3U playlists. Client-side
dynamic playlists are distinct; save their contents to an MPD playlist if they
need to be shared with other clients.

Home Manager configures the local endpoint, disables Euphonica's MPRIS service
and autostart/background mode, and sets the exit action to do nothing. The
visualizer is disabled to avoid unnecessary audio capture and resource use.
These managed settings are reapplied at Home Manager activation; other UI
preferences remain user-owned. On NixOS, dconf support must be enabled (the
standard Hyprland system module enables it by default).

Closing the client should leave MPD playing. Verify this and the existing
playlist operations on the live host before treating the migration as complete.

## Playback controls

Use Euphonica for playback, queue and playlist control. Waybar no longer
contains a managed-music widget or its mouse controls.

The primary keyboard delete gesture is:

```text
Super+Shift+Delete -> permanently delete the current managed-library track
```

The keyboard gesture calls the managed-library operation. The helper resolves the current MPD database URI, rejects URLs/absolute/traversal paths, and requires exactly one matching beets item. It commits the forced beets delete (`beet remove -d -f`) first; only after that succeeds does it prune the deleted URI from the current MPD queue and persisted MPD playlists, then request an MPD database update. Direct filesystem deletion is not used.

The guarded deletion helper lives under `~/.local/libexec` and is deliberately not a user-facing CLI command. The Technetium profile does not enable managed MPD.

Useful diagnostics:

```sh
systemctl --user status mpd mpd-mpris
journalctl --user -u mpd -u mpd-mpris
playerctl --player=mpd status
mpc status
euphonica
```

## Configctl ownership

The workflow is represented explicitly in the dotfiles configctl app-contract surface:

- **MPD** is active as a `native-include` contract. Home Manager owns the generated root config; MPD loads configctl-controlled `custom.d/*.conf` and `local.conf` through `include_optional`.
- **Euphonica** uses GSettings via Home Manager. No new configctl renderer or ownership transfer is needed.
- **beets** is a planned `compose` contract. The existing `config.yaml` remains user-owned until takeover can preserve personal import/plugin settings safely.

The normal MPD configctl workflow is:

```sh
configctl status mpd
configctl adopt mpd
# edit ~/.config/mpd/custom.d/<name>.conf or ~/.config/mpd/local.conf
configctl status mpd
configctl promote mpd <name>.conf
```

`local.conf` remains machine-local and unpromoted.

## Beets integration

Home Manager writes `~/.config/beets/dotfiles-mpd.yaml` with MPD, playlist, and smart-playlist settings. To opt the existing beets configuration into the deeper integration while preserving current settings:

```yaml
include: dotfiles-mpd.yaml
plugins: <existing plugins> mpdupdate playlist smartplaylist
```

If `include` or `plugins` already exists, extend rather than replace it.

The generated smart-playlist configuration includes `recently-added.m3u` for tracks added in the last four weeks. Regenerate smart playlists with:

```sh
beet splupdate
```

The core MPD library does not depend on the optional plugin step: MPD filesystem auto-update keeps its derived index current as beets changes tags or paths.

## Safety boundary

Managed-library deletion goes through beets first-class library operations and is then projected to MPD. The old mpv-specific `music-dislike`/trash path has been removed because directly deleting files would bypass the canonical beets database.
