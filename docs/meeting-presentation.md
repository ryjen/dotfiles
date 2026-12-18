# Meeting Presentation Workflow

Operator runbook for the Dubnium meeting and presentation workspace session.

## Independent Application and Camera Options

Meeting workspace/privacy UX and application selection are independent Home
Manager options. On the workstation, these are enabled explicitly by the
workstation profile; other profiles retain the option defaults.

```nix
dotfiles.meeting = {
  enable = true;             # Workspace and privacy UX (legacy OBS tools retained)
  zoom.enable = true;        # Zoom application and optional meeting window rule
  teams.enable = true;       # Teams window matching only; no browser installation
  phoneCamera.enable = true; # USB-only camera helper and its dependencies
};
```

Disabling `meeting.enable` does not uninstall Zoom or the phone camera helper.
On graphical workstation and laptop profiles with user systemd support, Eww
quote-overlay tooling remains installed independently. OBS templates, masks and
scene hotkeys also remain installed when `programs.obs-studio.enable = true`.
Existing meeting-enabled profiles retain their OBS tooling for compatibility
with externally installed OBS. No OBS package is implied by meeting mode.
The existing clipboard-history and meeting-privacy service gate is unchanged;
restore any active privacy journal before disabling meeting mode or retiring
its services. Presentation shortcuts alone do not suppress notifications or
suspend clipboard history.
Disabling `zoom.enable` or `phoneCamera.enable` does not disable meeting UX.
Chromium and Firefox are owned by `dotfiles.profiles.browser.enable`; Teams
uses an ordinary browser tab and does not install or require a dedicated PWA.

Native Android USB Webcam/UVC is preferred when offered by the phone. Otherwise,
current Dubnium `main` uses the opt-in NixOS
`dubnium.videoMeeting.virtualCamera.enable` option for the loopback sink.
On Dubnium, the enabled host profile reserves `/dev/video10` with
`exclusive_caps=1` for browser compatibility. Run `dubctl phone camera devices`,
`dubctl phone camera cameras`, and then `dubctl phone camera back` or `front`.
The extension may also be executed directly as `dubctl-phone-camera`.
It uses USB ADB, captures no audio, and starts only when explicitly invoked.
On Android 12+ it captures a phone camera directly; on Android 11 and older,
scrcpy cannot capture cameras, so the helper mirrors the Android display into
the loopback device and the meeting sees the phone screen (open the camera app
on the phone as the video content).
The helper can use an optional `/dev/dubnium-camera` alias if one exists, but
the current host module does not create that alias; it otherwise discovers
the `v4l2loopback` device through sysfs.

## On-demand OBS installation and independent audio

The Dubnium Home Manager profile enables the native `programs.obs-studio.enable`
option by default. Other profiles can opt in using that same option; OBS is
not started automatically. No additional virtual camera is provisioned.

The Dubnium profile also installs a user-level WirePlumber configuration
fragment disabling automatic Bluetooth headset-profile switching. Select the
external microphone and Bluetooth stereo output independently using
`wpctl status --name`, `wpctl set-default ID`, or the meeting application's
device settings. PipeWire numeric IDs are transient; WirePlumber remembers
device names. Keep device identifiers and camera bindings local.
After the next authorized activation and session restart, verify
`wpctl settings bluetooth.autoswitch-to-headset-profile`. A previously saved
runtime setting can override the fragment; inspect it before clearing an
override. This setting does not forbid manual headset-profile selection.

## Composed screen sharing

Use the existing OBS profile and collection (see Tier 3). The init contract
creates missing files only and refuses to replace an existing collection.
Keep custom scenes and local device bindings writable in OBS. Do not import
a replacement over a working collection.

1. Select the intended window or display through the PipeWire portal. Keep
   capture hidden until ready. Fit the capture to the canvas, using
   Scale to inner bounds for windows that resize.
2. Select the physical USB camera or a qualified phone camera as the camera
   source. Keep the camera above the screen source. In OBS Settings > Audio,
   disable global audio devices for this presentation profile; choose the
   microphone and speakers directly in the meeting application.
3. Add Image Mask/Blend to the camera source and select Alpha Mask (Color
   Channel), with white as the mask color and filter opacity at 100%.
   Choose the mask matching the uncropped source aspect ratio from
   `$XDG_DATA_HOME/dubnium/obs/v1/masks/` (default:
   `~/.local/share/dubnium/obs/v1/masks/`):
   - `camera-circle-640x480.png`: recommended for 640×480 (4:3); centered
     circle, 200 px radius, Gaussian feathering with 10 px sigma and a
     transparent perimeter. Preserve aspect ratio when resizing.
   - `camera-feathered.png`: existing 16:9 rounded rectangle.
   Optionally add Color Correction with 90% opacity. Keep the mask's
   Stretch Image option disabled. If the full-frame camera should remain
   unfiltered, apply the overlay filters to a camera-only group at the
   camera's aspect ratio, then resize the group uniformly.
4. Share an OBS windowed projector when the meeting client and portal support
   it, to retain screen-share text quality. Alternatively use OBS Virtual
   Camera when qualified; only one producer may own the existing loopback
   device at a time. Never feed that same device back into OBS as its input
   while OBS is writing to it. Stop the phone bridge before using the shared
   loopback as OBS output.
5. Verify remote readability and audio in Zoom, Meet and Teams separately.
   Portal availability alone does not prove capture works. Keep meeting
   controls outside the shared window. Stop sharing or select an explicitly
   blank scene before exposing private content.

The existing portable template deliberately starts with all capture items
hidden. To add a full-frame Camera scene, create a new scene and reuse the
unfiltered camera source, fitting it to the canvas without stretching. For
an overlay-specific mask, put the reused camera source into a group in
the presentation scene and apply the mask to the group, not the original
camera or a full-canvas 16:9 scene. To add a
Privacy scene, create an empty scene with no capture or audio sources.
Verify its output before relying on it; it cannot hide content shared
directly outside OBS. Stop the meeting client's share before opening
sensitive material. No automatic template migration is performed.
The existing meeting privacy and clipboard lifecycle remains unchanged.

## Four-mode presentation control

The optional presentation leaf executables control OBS composition only.
Each is independently discoverable by Dubctl and directly executable, with
one shared user-session implementation under `~/.local/libexec/dubnium-obs-control`.
The separate entry points support individual launcher commands without
duplicating control logic. There is no `dubctl-present` parent executable.
Check `dubctl commands --format json` for selected, non-shadowed
`present camera`, `present demo`, `present presentation`, `present off`
and `present status` paths; then check each nested command's `--help`.
Nested command reachability requires qualification on the installed Dubctl.
If discovery is unavailable, use the direct executables; do not change
the core resolver.

| Command (direct executable) | Scene | OBS shortcut |
| --- | --- | --- |
| `dubctl-present-camera` | Camera | Ctrl+Alt+Shift+1 |
| `dubctl-present-demo` | Demo | Ctrl+Alt+Shift+2 |
| `dubctl-present-presentation` | Presentation | Ctrl+Alt+Shift+3 |
| `dubctl-present-off` | Off | Ctrl+Alt+Shift+4 |
| `dubctl-present-status` | Read-only collection check; program scene unknown | None |

With sharing and virtual camera stopped, import
`~/.local/share/dubnium/obs/v1/scene-modes.json` in OBS using Scene
Collection > Import. Select **Dubnium Presentation Modes**. This is a
separate opt-in collection; do not replace or re-import over an existing
collection. The original Configctl initializer and legacy shortcuts are
unchanged. The new collection starts on Off with all capture items hidden.
Disable Studio Mode, select Cut and Program output, disable OBS global
audio devices, bind the camera and screen locally, and enable only the
intended items. Group the Demo camera at its native 4:3 aspect ratio, add Image Mask/Blend
to the group (not the shared camera), choose Alpha Mask (Color Channel),
and select `~/.local/share/dubnium/obs/v1/masks/camera-circle-640x480.png`.
Resize the group uniformly. This keeps the full Camera scene unfiltered. The portable collection does
not embed a machine-local mask path or camera binding. Use synthetic
content to verify every scene and the four hotkey assignments before
sharing. Leave Off empty. Do not use the CLI as a privacy guarantee.

The relay requires exactly one non-projector OBS control window with an
English OBS title containing the profile label and ending in ` - Scenes: Dubnium Presentation Modes`. Other
titles/collections are refused; use the OBS UI if running a translated
interface or if the window title differs. Success confirms only compositor
acknowledgement; OBS may still ignore the hotkey or change preview instead
of program output. Status reports unknown rather than recording the last
request. Exit 2 indicates invalid arguments; exit 1 indicates an unavailable
or ambiguous target, incompatible collection or failed dispatch. No
WebSocket, daemon, privilege or persistent mode state is introduced.

After verifying the new collection and confirming the intended shortcuts
are free, opt in to the following replacements in the user-owned
`~/.config/hypr/local.conf`. Remove these local overrides to revert to
the legacy mappings. Do not apply them until qualification succeeds.

```ini
unbind = SUPER CTRL, 1
unbind = SUPER CTRL, 2
unbind = SUPER CTRL, 3
bind = SUPER CTRL, 1, exec, ~/.local/bin/dubctl-present-camera
bind = SUPER CTRL, 2, exec, ~/.local/bin/dubctl-present-demo
bind = SUPER CTRL, 3, exec, ~/.local/bin/dubctl-present-presentation
bind = SUPER CTRL, 4, exec, ~/.local/bin/dubctl-present-off
```

Off is only blank OBS program composition; it does not stop hardware
capture, mute meeting audio, close a direct share, or restore meeting
privacy services. Verify the program output and stop sharing directly in
the client before accessing private content.

## Ownership Boundaries

- **Generated meeting fragment** (`hypr/custom.d/meeting.conf`): owned by
  `modules/home/meeting.nix`. Do not edit manually; changes are overwritten
  on activation.
- **Generated OBS hotkeys** (`hypr/custom.d/obs-hotkeys.conf`): separate from
  meeting workspace rules; owned by `modules/home/meeting.nix`. Existing
  shortcut meanings are preserved.
- **OBS immutable templates** (`files/home/.local/share/dubnium/obs/v1/`):
  shipped by the Home Manager meeting module and installed via `xdg.dataFile`. The executor
  copies them into the live OBS profile on first `configctl init apply
  obs-presentation`.
- **Waybar rendered config**: owned by `modules/home/waybar.nix`. Templates in
  `files/home/.config/waybar/` contain placeholders; the rendered JSON is
  generated at activation.
- **Mako config**: `files/home/.config/mako/config` contains the
  `[mode=dubnium-meeting]` section that hides notifications during meeting
  mode.
- **Lifecycle helper**: `files/home/.local/libexec/dubnium-meeting-mode`
  manages Mako mode, cliphist state, and presentation output workspace.
- **Normal user config**: files in `files/home/.config/hypr/adopted.d/`,
  `custom.d/`, and `~/.local/bin/` are user-owned and may be customized.

## Safety Guarantees

- Meeting mode is fail-closed: any start/stop error leaves
  `phase=recovery-needed` in the journal and requires explicit recovery.
- Clipboard history is blocked during meeting mode; cliphist is stopped before
  any Mako mode change.
- Presentation output receives only the constant Waybar presentation bar; no
  Eww overlay opens there.
- No `exec` or `exec-once` directives are generated in the meeting fragment.
- OBS templates contain no machine-local camera identifiers, URLs, tokens, or
  stream keys.

## One-Display Workflow

On a single-monitor setup (no `presentationOutput` configured):

1. Toggle the meeting special workspace with `SUPER+G`.
2. Move windows into the special workspace with `SUPER+SHIFT+G`.
3. OBS scene switching uses `SUPER+CTRL+1/2/3`.
4. Presentation output mapping is not configured; the special workspace is
   visible on the only display.

## Two-Display Workflow

With `dotfiles.meeting.presentationOutput = "DP-1"`:

1. `SUPER+P` moves focus to the presentation workspace on DP-1.
2. `SUPER+SHIFT+P` moves the focused window to the presentation workspace.
3. `SUPER+G` toggles the meeting special workspace (private on any output).
4. `SUPER+SHIFT+G` moves a window into the meeting special workspace.
5. OBS scenes switch with `SUPER+CTRL+1/2/3`.

The presentation workspace on DP-1 shows only the constant Waybar bar and
whatever window is placed there. Normal Waybar is absent from that output.

## hyprctl Monitors/Clients Troubleshooting

```bash
# List active monitors and their connectors
hyprctl monitors -j

# List all clients with class, title, and workspace
hyprctl clients -j

# Filter for Zoom/Teams
hyprctl clients -j | jq '.[] | select(.class | test("zoom|Zoom|firefox|edge"; "i"))'
```

## Meeting Start/Status/Stop

```bash
# Start meeting mode (Mako hidden, cliphist stopped)
systemctl --user start dubnium-meeting-mode.service

# Check status
systemctl --user status dubnium-meeting-mode.service

# Stop meeting mode (Mako restored, cliphist restarted)
systemctl --user stop dubnium-meeting-mode.service
```

The service is `Type=oneshot` with `RemainAfterExit=true`. Start runs
`dubnium-meeting-mode start`; stop runs `dubnium-meeting-mode stop`.

## Notification and Clipboard Behavior

- **Notifications**: Mako enters `dubnium-meeting` mode on start, which sets
  `invisible=1`. All notifications are suppressed. On stop, the previous Mako
  mode is restored.
- **Clipboard history**: cliphist (`wl-paste --watch cliphist store`) is
  stopped before Mako mode change and restarted after. Clipboard picker (wofi
  or rofi) is blocked during meeting mode via the clipboard gate.

## Tier 1: Phone Participant

For a phone-based participant (no screen share, no camera):

1. Start meeting mode.
2. The phone audio authority is the single source of audio.
3. OBS is not required; use `SUPER+G` for the private meeting workspace.
4. Normal Waybar remains on all outputs.

## Tier 2: Host-Provided UVC Camera

For a host-provided USB video class camera:

1. Start meeting mode.
2. Select the camera device in `user.local.nix`:
   ```nix
   dotfiles.meeting.cameraDevice = "/dev/video0";
   ```
3. Run `configctl init apply obs-presentation` to install the OBS profile
   with the camera device injected.
4. Use `SUPER+CTRL+3` to toggle the camera overlay in OBS.
5. Use `SUPER+CTRL+1` for code-only scene, `SUPER+CTRL+2` for code+camera.

## Tier 3: Explicit OBS Setup

For a full OBS presentation setup:

1. Start meeting mode.
2. Apply the OBS init contract:
   ```bash
   configctl init apply obs-presentation --allow mutable-user-state --yes
   ```
3. Verify the profile and collection are installed:
   ```bash
   configctl init verify obs-presentation --json
   ```
4. OBS scene switching: `SUPER+CTRL+1` (code only), `SUPER+CTRL+2`
   (code+camera), `SUPER+CTRL+3` (camera toggle).
5. The presentation output (DP-1) receives only the Waybar presentation bar.

## Normal Stop

```bash
systemctl --user stop dubnium-meeting-mode.service
```

This restores Mako mode, restarts cliphist, and clears the presentation
output workspace mapping. No OBS state is modified.

## Stale Recovery

If meeting mode was interrupted (e.g., crash, power loss):

```bash
# Check the session doctor
dub-session-doctor

# Manually recover
dubnium-meeting-mode recover
```

Recovery requires `systemctl` to query cliphist state. If `systemctl` is
unavailable, recovery fails closed with `phase=recovery-needed`.

## Pre-Interview Checklist

- [ ] **Echo**: Test audio with a colleague before the interview.
- [ ] **Readability**: Ensure terminal font size is adequate for screen share.
- [ ] **Framing**: Check camera framing with `SUPER+CTRL+2`.
- [ ] **Notifications**: Verify Mako is in `dubnium-meeting` mode (no popups).
- [ ] **Waybar**: Confirm normal Waybar is absent from the presentation output.
- [ ] **Eww overlay**: Confirm Eww does not open on the presentation output.
- [ ] **Clipboard UI**: Verify clipboard picker is blocked during meeting mode.
- [ ] **Accidental disclosure**: Check `hyprctl clients -j` for stray windows
  on the presentation output.
- [ ] **OBS scenes**: Verify `SUPER+CTRL+1/2/3` switches scenes correctly.
- [ ] **Meeting mode off**: Run `systemctl --user stop
  dubnium-meeting-mode.service` after the interview.

## Interactive Verification

Actual Zoom/Teams/OBS `class` and `title` values must be checked interactively
on the target system. The default regex patterns in `meeting.nix` are
placeholders:

```nix
teamsClassRegex = "^(firefox|Microsoft-edge|microsoft-edge)$";
teamsTitleRegex = "^Microsoft Teams.*$";
```

If the actual class or title differs, adjust the values in `user.local.nix`:

```nix
dotfiles.meeting.teamsClassRegex = "^(your-actual-class)$";
dotfiles.meeting.teamsTitleRegex = "^(your-actual-title)$";
```

## Special Workspace Privacy Note

The meeting special workspace (`special:meeting`) is **not inherently private**.
It is visible on whichever output has focus when toggled with `SUPER+G`. On a
two-display setup, ensure sensitive windows are moved to the special workspace
from the private output, not the presentation output.
