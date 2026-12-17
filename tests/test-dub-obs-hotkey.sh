#!/usr/bin/env bash
set -euo pipefail

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
helper="$root/files/home/.local/bin/dub-obs-hotkey"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/hyprctl" <<'MOCKEOF'
#!/bin/sh
case "$*" in
  "clients -j")
    if [ "${CLIENTS_FAIL:-0}" = 1 ]; then exit 1; fi
    printf '%s\n' "${CLIENTS_JSON:?}"
    exit 0
    ;;
esac
printf 'hyprctl %s\n' "$*" >> "${HYPRCTL_LOG:?}"
if [ "${DISPATCH_FAIL:-0}" = 1 ]; then
  exit 1
fi
printf '%s\n' "${DISPATCH_REPLY:-ok}"
MOCKEOF
chmod +x "$tmp/hyprctl"

export PATH="$tmp:$PATH"
export HYPRCTL_LOG="$tmp/hyprctl.log"

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

run_helper() {
	local action=$1
	: >"$HYPRCTL_LOG"
	bash "$helper" "$action" >"$tmp/stdout" 2>"$tmp/stderr"
}

assert_no_dispatch() {
	[[ ! -s $HYPRCTL_LOG ]] || fail "unexpected dispatch: $(<"$HYPRCTL_LOG")"
}

assert_dispatch() {
	local expected=$1
	local actual
	actual=$(<"$HYPRCTL_LOG")
	[[ $actual == "$expected" ]] || fail "expected '$expected', got '$actual'"
}

CLIENTS_JSON='[]'
export CLIENTS_JSON
run_helper code-only || fail "no clients must be a no-op"
assert_no_dispatch

CLIENTS_JSON='[{"address":"0xc0","class":"com.obsproject.Studio","title":"OBS Studio"}]'
run_helper code-only || fail "one control window must dispatch"
assert_dispatch 'hyprctl dispatch sendshortcut CTRL ALT,1,address:0xc0'

CLIENTS_JSON='[
  {"address":"0xc0","class":"com.obsproject.Studio","title":"OBS Studio"},
  {"address":"0xc1","class":"com.obsproject.Studio","title":"Fullscreen Projector (Code Only)"}
]'
run_helper code-camera || fail "a projector must not make the control target ambiguous"
assert_dispatch 'hyprctl dispatch sendshortcut CTRL ALT,2,address:0xc0'

CLIENTS_JSON='[{"address":"0xc1","class":"com.obsproject.Studio","title":"Windowed Projector (Code Only)"}]'
run_helper camera-toggle || fail "projector-only clients must be a no-op"
assert_no_dispatch

CLIENTS_JSON='[
  {"address":"0x1","class":"com.obsproject.Studio","title":"OBS Studio"},
  {"address":"0x2","class":"com.obsproject.Studio","title":"OBS Studio - Profile"}
]'
if run_helper code-only; then
	fail "two control windows must be rejected"
fi
assert_no_dispatch

CLIENTS_JSON='{malformed'
if run_helper code-only; then
	fail "malformed client JSON must be rejected"
fi
assert_no_dispatch

CLIENTS_JSON='[{"address":"0xc0","class":"com.obsproject.Studio","title":"OBS Studio"}]'
DISPATCH_FAIL=1
export DISPATCH_FAIL
if run_helper camera-toggle; then
	fail "dispatch failure must be returned"
fi
assert_dispatch 'hyprctl dispatch sendshortcut CTRL ALT,3,address:0xc0'
unset DISPATCH_FAIL

if run_helper unsupported; then
	fail "unsupported actions must be rejected"
fi
assert_no_dispatch

: >"$HYPRCTL_LOG"
if bash "$helper" code-only extra >"$tmp/stdout" 2>"$tmp/stderr"; then
	fail "extra arguments must be rejected"
fi
assert_no_dispatch

present="$root/files/home/.local/bin/dubctl-present"
run_present() {
  : >"$HYPRCTL_LOG"
  bash "$present" "$@" >"$tmp/stdout" 2>"$tmp/stderr"
}

CLIENTS_JSON='[]'
run_present --help || fail "help must be side-effect free"
assert_no_dispatch
if run_present off; then fail "missing OBS must fail"; fi
assert_no_dispatch
CLIENTS_JSON='[{"address":"0x123","class":"com.obsproject.Studio","title":"OBS 32 - Profile: Test - Scenes: Legacy"}]'
if run_present off; then fail "wrong collection must fail"; fi
assert_no_dispatch
CLIENTS_JSON='[{"address":"0x123","class":"com.obsproject.Studio","title":"OBS 32 - Profile: Test - Scenes: Dubnium Presentation Modes"}]'
run_present status || fail "status must succeed"
assert_no_dispatch
grep -q 'Active program scene: unknown' "$tmp/stdout" || fail "status must not claim scene"
key=0
for mode in camera demo presentation off; do
  key=$((key + 1))
  run_present "$mode" || fail "$mode must dispatch"
  assert_dispatch "hyprctl dispatch sendshortcut CTRL ALT SHIFT,$key,address:0x123"
  grep -q 'program scene unverified' "$tmp/stdout" || fail "dispatch must not claim activation"
done
DISPATCH_FAIL=1
export DISPATCH_FAIL
if run_present off; then fail "failed dispatch must fail"; fi
unset DISPATCH_FAIL
DISPATCH_REPLY=error
export DISPATCH_REPLY
if run_present off; then fail "unacknowledged dispatch must fail"; fi
unset DISPATCH_REPLY
CLIENTS_FAIL=1
export CLIENTS_FAIL
if run_present off; then fail "failed inventory must fail"; fi
assert_no_dispatch
unset CLIENTS_FAIL
CLIENTS_JSON='{"not":"an array"}'
if run_present status; then fail "malformed inventory must fail"; fi
assert_no_dispatch
CLIENTS_JSON='[{"address":"0x123","class":"com.obsproject.Studio","title":"OBS 32 - Scenes: Dubnium Presentation Modes"}]'
if run_present off; then fail "incomplete control title must fail"; fi
assert_no_dispatch
CLIENTS_JSON='[{"address":"0x123,bad","class":"com.obsproject.Studio","title":"OBS 32 - Profile: Test - Scenes: Dubnium Presentation Modes"}]'
if run_present off; then fail "invalid address must fail"; fi
assert_no_dispatch
CLIENTS_JSON='[{"address":"0x123","class":"com.obsproject.Studio","title":"OBS 32 - Profile: Test - Scenes: Dubnium Presentation Modes"},{"address":"0x456","class":"com.obsproject.Studio","title":"OBS 32"}]'
if run_present off; then fail "ambiguous windows must fail"; fi
assert_no_dispatch
if run_present camera extra; then fail "extra argv must fail"; fi
assert_no_dispatch
# Exercise installed executable names with a sandbox-safe shebang.
mkdir -p "$tmp/bin"
for name in dubctl-present dub-obs-hotkey; do
  {
    printf '#!%s\n' "$(command -v bash)"
    tail -n +2 "$root/files/home/.local/bin/$name"
  } >"$tmp/bin/$name"
  chmod +x "$tmp/bin/$name"
done
export PATH="$tmp/bin:$PATH"
dubctl-present --help >"$tmp/stdout" || fail "installed help must succeed"
grep -q 'Usage: dubctl-present' "$tmp/stdout" || fail "missing help"
CLIENTS_JSON='[]'
dub-obs-hotkey code-only || fail "installed legacy wrapper must succeed without OBS"
printf 'dubctl-present relay tests passed\n'
