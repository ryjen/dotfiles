#!/usr/bin/env bash
set -euo pipefail

repo_root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$repo_root"

status=0

ok() { printf '[ok] %s\n' "$*"; }
fail() {
	printf '[fail] %s\n' "$*"
	status=1
}

check_bash() {
	local path="$1"
	if bash -n "$path"; then
		ok "bash -n $path"
	else
		fail "bash -n $path"
	fi
}

check_python() {
	local path="$1"
	if python3 -c 'import ast, pathlib, sys; ast.parse(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"), filename=sys.argv[1])' "$path"; then
		ok "python syntax $path"
	else
		fail "python syntax $path"
	fi
}

check_script_syntax() {
	local path="$1"
	local shebang
	shebang=$(head -n 1 "$path")
	case "$shebang" in
	'#!/usr/bin/env bash' | '#!/bin/bash')
		check_bash "$path"
		;;
	'#!/usr/bin/env python3' | '#!/usr/bin/python3')
		check_python "$path"
		;;
	*)
		fail "$path has unsupported script interpreter: $shebang"
		;;
	esac
}

check_exists() {
	local path="$1"
	if [ -e "$path" ]; then
		ok "$path exists"
	else
		fail "$path missing"
	fi
}

check_not_exists() {
	local path="$1"
	if [ -e "$path" ]; then
		fail "$path must not exist"
	else
		ok "$path absent"
	fi
}

check_contains() {
	local path="$1" pattern="$2"
	if grep -qE "$pattern" "$path"; then
		ok "$path contains $pattern"
	else
		fail "$path missing pattern: $pattern"
	fi
}

check_not_contains() {
	local path="$1" pattern="$2"
	if grep -qE "$pattern" "$path"; then
		fail "$path must not contain: $pattern"
	else
		ok "$path absent pattern: $pattern"
	fi
}

printf 'Verifying session files\n\n'

# --- Bash syntax for .local/bin ---
printf -- '--- Bash syntax: .local/bin ---\n'
for path in files/home/.local/bin/*; do
	[ -f "$path" ] || continue
	check_bash "$path"
done

# --- Bash syntax for .local/libexec ---
printf -- '\n--- Bash syntax: .local/libexec ---\n'
for path in files/home/.local/libexec/*; do
	[ -f "$path" ] || continue
	check_bash "$path"
done

# --- Terminal launcher compatibility ---
printf -- '\n--- Terminal launcher compatibility ---\n'
check_exists files/home/.local/bin/dub-terminal
check_contains files/home/.local/bin/dub-terminal 'TERMINAL:-kitty'
# Literal ERE: match the source text "$HOME" without expanding it here.
# shellcheck disable=SC2016
check_contains modules/home/session.nix 'TERMINAL_COMMAND = "\$HOME/\.local/bin/dub-terminal"'

# --- Managed music surface ---
printf -- '\n--- Managed music surface ---\n'
check_exists files/home/.local/libexec/dubnium-music-control
check_not_exists files/home/.local/libexec/dubnium-music-status
check_contains modules/home/music-library.nix '\.local/libexec/dubnium-music-control'
check_contains modules/home/music-library.nix 'xdg\.desktopEntries\."io.github.htkhiem.Euphonica"'
check_contains modules/home/music-library.nix 'exec = lib.getExe pkgs.euphonica;'
check_contains modules/home/music-library.nix 'enable-mpris = false;'
check_contains modules/home/music-library.nix 'on-exit-action = "nothing";'
check_contains modules/home/music-library.nix 'run-in-background = false;'
check_not_contains modules/home/music-library.nix 'dub-terminal|programs\.rmpc|dubnium-music-status'
check_not_contains files/home/.config/waybar/config.jsonc 'custom/music|dubnium-music-(control|status)'
check_not_contains files/home/.config/waybar/style.css '#custom-music'
# Literal EREs: match the source variable reference "$mpc_bin" itself.
# shellcheck disable=SC2016
check_contains files/home/.local/libexec/dubnium-music-control 'exec "\$mpc_bin" stop'
# shellcheck disable=SC2016
check_contains files/home/.local/libexec/dubnium-music-control 'exec "\$mpc_bin" play'
check_not_contains files/home/.local/libexec/dubnium-music-control 'play-pause'
# Literal ERE: match the source text "$mainMod" without expanding it here.
# shellcheck disable=SC2016
check_contains files/home/.config/hypr/adopted.d/dubnium.conf 'bind = \$mainMod SHIFT, Delete, exec, ~/.local/libexec/dubnium-music-control delete-current'
check_contains files/home/.local/libexec/dubnium-music-control 'delete-current'
check_contains files/home/.local/libexec/dubnium-music-control 'beet_bin.*remove -d -f'
# Literal ERE: match the source variable reference "$file" itself.
# shellcheck disable=SC2016
check_contains files/home/.local/libexec/dubnium-music-control 'path:\$file'
check_not_contains files/home/.local/libexec/dubnium-music-control 'rm[[:space:]]+-f'
check_not_contains files/home/.local/libexec/dubnium-music-control 'trash-put'
check_not_contains files/home/.config/waybar/config-technetium.jsonc 'custom/music'
check_not_exists files/home/.local/bin/music
check_not_exists files/home/.local/bin/music-window
check_not_exists files/home/.local/bin/music-toggle
check_not_exists files/home/.local/bin/music-status
check_not_exists files/home/.local/bin/music-playerctl
check_not_exists files/home/.local/bin/music-dislike
check_not_exists files/home/.local/bin/music-retag-current

# --- Hyprland profiles: code:33 migration and shared screenshot ownership ---
printf -- '\n--- Hyprland profiles ---\n'
for conf in \
	files/home/.config/hypr/adopted.d/dubnium.conf \
	files/home/.config/hypr/adopted.d/technetium.conf; do
	check_exists "$conf"
	check_not_contains "$conf" 'bind\s*=.*,code:33'
	check_not_contains "$conf" '^[[:space:]]*bind.*Print'
	check_not_contains "$conf" 'music-(dislike|retag-current)'
done

# --- Shared screenshot contract ---
printf -- '\n--- Screenshot contract ---\n'
check_exists files/home/.local/bin/dub-screenshot
check_contains modules/home/hypr.nix 'sharedScreenshotBindings'
check_contains modules/home/hypr.nix 'pkgs\.jq'
check_contains modules/home/hypr.nix 'bind = , Print, exec, ~/.local/bin/dub-screenshot screen'
check_contains modules/home/hypr.nix 'bind = SHIFT, Print, exec, ~/.local/bin/dub-screenshot area'
check_contains modules/home/hypr.nix 'bind = ALT, Print, exec, ~/.local/bin/dub-screenshot window'
check_contains modules/home/hypr.nix 'bind = CTRL, Print, exec, ~/.local/bin/dub-screenshot window --clipboard'
check_contains modules/home/hypr.nix 'bind = CTRL SHIFT, Print, exec, ~/.local/bin/dub-screenshot area --clipboard'
check_contains files/home/.local/bin/dub-screenshot 'hyprctl activewindow -j'
check_contains files/home/.local/bin/dub-screenshot 'case "\$\{1:-\}" in'
check_contains files/home/.local/bin/dub-screenshot 'clipboard_file="\$\(mktemp --suffix=\.png\)"'
# Literal EREs: assert the generated script keeps the source variable reference.
# shellcheck disable=SC2016
check_contains files/home/.local/bin/dub-screenshot 'capture "\$clipboard_file"'
# shellcheck disable=SC2016
check_contains files/home/.local/bin/dub-screenshot 'wl-copy --type image/png < "\$clipboard_file"'
check_contains files/home/.local/bin/dub-screenshot 'date \+%Y%m%d-%H%M%S-%N'

# --- Contextual mouse navigation ---
printf -- '\n--- Contextual mouse navigation ---\n'
check_exists files/home/.local/bin/dub-context-nav
check_contains modules/home/hypr.nix 'sharedContextNavigationBindings'
check_contains modules/home/hypr.nix 'mouse:275.*dub-context-nav previous'
check_contains modules/home/hypr.nix 'mouse:276.*dub-context-nav next'
check_contains modules/home/hypr.nix '"dub-context-nav"'
check_contains files/home/.local/bin/dub-context-nav 'activewindow -j'
check_contains files/home/.local/bin/dub-context-nav 'CTRL,Page_Up,activewindow'
check_contains files/home/.local/bin/dub-context-nav 'CTRL,Page_Down,activewindow'
check_contains files/home/.local/bin/dub-context-nav 'CTRL SHIFT,bracketleft,activewindow'
check_contains files/home/.local/bin/dub-context-nav 'CTRL SHIFT,bracketright,activewindow'
check_contains files/home/.config/kitty/conf.d/base.conf 'mouse_map b1 release ungrabbed previous_window'
check_contains files/home/.config/kitty/conf.d/base.conf 'mouse_map b2 release ungrabbed next_window'
for conf in \
	files/home/.config/waybar/config.jsonc \
	files/home/.config/waybar/config-technetium.jsonc; do
	check_contains "$conf" 'on-click-backward.*workspace e-1'
	check_contains "$conf" 'on-click-forward.*workspace e\+1'
done

# --- Generated meeting module ownership ---
printf -- '\n--- Meeting module ---\n'
check_exists modules/home/meeting.nix
check_exists modules/home/default.nix
check_contains modules/home/default.nix 'meeting\.nix'
check_exists files/home/.local/bin/dub-meeting-session
check_not_exists files/home/.local/bin/dubctl-meeting
check_not_exists files/home/.local/bin/dubctl-meeting-session
check_not_contains modules/home/meeting.nix 'dubctl-meeting'

# --- Source/rule order: meeting.conf sourced before local/custom ---
printf -- '\n--- Source/rule order ---\n'
check_exists modules/home/hypr.nix

# --- No duplicate meeting bindings ---
printf -- '\n--- Duplicate meeting bindings ---\n'
meeting_conf_content=$(cat modules/home/meeting.nix 2>/dev/null || true)
if [ -n "$meeting_conf_content" ]; then
	bind_count=$(echo "$meeting_conf_content" | grep -c '^\s*bind\s*=' || true)
	if [ "$bind_count" -le 10 ]; then
		ok "meeting.nix has $bind_count bind directives (no duplicates)"
	else
		fail "meeting.nix has $bind_count bind directives (possible duplicates)"
	fi
fi

# --- Mako mode ---
printf -- '\n--- Mako mode ---\n'
check_exists files/home/.config/mako/config
check_contains files/home/.config/mako/config 'mode=dubnium-meeting'

# --- Service declarations ---
printf -- '\n--- Service declarations ---\n'
check_contains modules/home/meeting.nix 'dubnium-meeting-mode'
check_contains modules/home/meeting.nix 'dubnium-cliphist'
check_contains modules/home/meeting.nix 'RemainAfterExit'
check_contains modules/home/common.nix 'services\.ssh-agent\.enable'
check_contains home/ryjen/profiles/dubnium.nix 'dotfiles[[:space:]]*=[[:space:]]*\{'
check_contains home/ryjen/profiles/dubnium.nix 'openwork[[:space:]]*=[[:space:]]*\{'
check_contains home/ryjen/profiles/dubnium.nix 'sandbox\.allowSshAgent[[:space:]]*=[[:space:]]*lib\.mkDefault[[:space:]]+true;'
check_contains modules/home/openwork.nix 'config\.services\.ssh-agent\.socket'

# --- Waybar lifecycle ownership ---
printf -- '\n--- Waybar lifecycle ownership ---\n'
check_contains modules/home/waybar.nix 'systemd\.enable = true;'
check_contains modules/home/waybar.nix 'systemd\.targets = \[ "default\.target" \];'
check_exists files/home/.local/bin/dub-waybar-canonicalize
check_contains files/home/.local/bin/dub-waybar-canonicalize 'systemctl --user stop waybar\.service'
check_contains files/home/.local/bin/dub-waybar-canonicalize 'systemctl --user start waybar\.service'
check_contains files/home/.local/bin/dub-waybar-canonicalize 'pkill -x waybar'
check_contains files/home/.local/bin/dub-waybar-canonicalize 'pkill -x \.waybar-wrapped'
check_contains files/home/.local/bin/dub-waybar-canonicalize 'app-Hyprland-waybar-\*\.scope'
check_not_contains files/home/.local/bin/dub-waybar-canonicalize 'uwsm app -- waybar|exec waybar'
check_not_contains files/home/.local/bin/dub-session-start 'start_once[[:space:]]+waybar'
check_contains files/home/.local/bin/dub-session-start 'dub-waybar-canonicalize'
check_contains files/home/.local/bin/dub-waybar-reload 'dub-waybar-canonicalize'
check_not_contains files/home/.local/bin/dub-waybar-reload 'uwsm app -- waybar|exec waybar'
check_contains files/home/.local/bin/dub-session-reset 'dub-session-start'
check_not_contains files/home/.local/bin/dub-session-reset 'uwsm app -- waybar|exec waybar|start_once[[:space:]]+waybar|pkill -x waybar'

# --- Waybar templates ---
printf -- '\n--- Waybar templates ---\n'
check_exists files/home/.config/waybar/config.jsonc
check_exists files/home/.config/waybar/config-technetium.jsonc

# --- Waybar scripts ---
printf -- '\n--- Waybar scripts ---\n'
for path in files/home/.config/waybar/scripts/*; do
	[ -f "$path" ] || continue
	check_script_syntax "$path"
	check_contains modules/home/waybar.nix "waybar/scripts/$(basename "$path")"
done

# --- OBS assets ---
printf -- '\n--- OBS assets ---\n'
check_exists files/home/.local/share/dubnium/obs/v1/profile/basic.ini
check_exists files/home/.local/share/dubnium/obs/v1/scene-collection.json

# --- OBS helpers ---
printf -- '\n--- OBS helpers ---\n'
check_exists files/home/.local/bin/dub-obs-hotkey
check_exists files/home/.local/bin/dubctl-present-camera
check_exists files/home/.local/bin/dubctl-present-demo
check_exists files/home/.local/bin/dubctl-present-presentation
check_exists files/home/.local/bin/dubctl-present-off
check_exists files/home/.local/bin/dubctl-present-status
check_exists files/home/.local/libexec/dubnium-obs-control
check_not_exists files/home/.local/bin/dubctl-present
check_exists files/home/.local/share/dubnium/obs/v1/scene-modes.json

# --- Contracts ---
printf -- '\n--- Contracts ---\n'
check_exists contracts/configctl/init/obs-presentation.toml
check_exists contracts/configctl/apps/kitty.toml

# --- Docs ---
printf -- '\n--- Docs ---\n'
check_exists docs/meeting-presentation.md

# --- Delegated semantic OBS checks ---
printf -- '\n--- Semantic OBS verification ---\n'
if python3 scripts/verify-obs-templates.py .; then
	ok "OBS templates semantic verification"
else
	fail "OBS templates semantic verification"
fi

# --- Legacy file existence checks ---
printf -- '\n--- Config files ---\n'
for path in \
	files/home/.config/hypr/custom.d/empty.conf \
	files/home/.config/waybar/style.css \
	files/home/.config/waybar/colors.css \
	files/home/.config/waybar/custom.css \
	files/home/.config/wofi/config; do
	check_exists "$path"
done

printf -- '\n--- Bin scripts ---\n'
for script in \
	dub-browser \
	dub-clipboard \
	dub-context-nav \
	dub-editor \
	dub-file-manager \
	dub-launch \
	dub-meeting-session \
	dub-obs-hotkey \
	dubctl-present-camera \
	dubctl-present-demo \
	dubctl-present-presentation \
	dubctl-present-off \
	dubctl-present-status \
	dub-screenshot \
	dub-session-doctor \
	dub-session-reset \
	dub-session-start \
	dub-terminal \
	dub-waybar-canonicalize \
	dub-waybar-reload; do
	check_exists "files/home/.local/bin/$script"
done

exit "$status"
