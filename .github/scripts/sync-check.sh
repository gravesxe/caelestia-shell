#!/usr/bin/env bash
# Post-merge checks for the shell fork (run by sync-upstream.sh after a successful build).
# 1. No new fuzzel usage crept in from upstream.
# 2. The built shell starts in a headless compositor and the picker IPC answers ("ok", or "no-screen" outside Hyprland).
set -uo pipefail

# --- 1. fuzzel allowlist: files that mention it on purpose (comments, docs) -------------
bad=$(git grep -il fuzzel -- . ':!FORK_PLAN.md' ':!README.md' ':!flake.lock' \
  ':!daemons/Pickers.qml' ':!modules/launcher/services/Clipboard.qml' \
  ':!plugin/src/Caelestia/Config/launcherconfig.hpp' ':!.github')
if [ -n "$bad" ]; then
  echo "fuzzel is referenced in files this fork has replaced:"; echo "$bad"; exit 1
fi

# --- 2. headless smoke test ----------------------------------------------------------
SHELL_BIN=$(readlink -f "${1:-result}")/bin/caelestia-shell
[ -x "$SHELL_BIN" ] || { echo "no $SHELL_BIN (build with: nix build .# -o result)"; exit 1; }

d=$(mktemp -d)
mkdir -p "$d/run" "$d/state" "$d/cache" "$d/config" "$d/home"; chmod 700 "$d/run"
export XDG_RUNTIME_DIR=$d/run XDG_STATE_HOME=$d/state XDG_CACHE_HOME=$d/cache \
  XDG_CONFIG_HOME=$d/config HOME=$d/home
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE

: > "$d/sway.conf"
nix run nixpkgs#sway -- -c "$d/sway.conf" >"$d/sway.log" 2>&1 & sway_pid=$!
cleanup() { kill "$shell_pid" "$sway_pid" 2>/dev/null; wait 2>/dev/null; }
trap cleanup EXIT

for _ in $(seq 60); do ls "$d"/run/wayland-* >/dev/null 2>&1 && break; sleep 1; done
export WAYLAND_DISPLAY=$(basename "$(ls "$d"/run/wayland-* | grep -v lock | head -1)")

"$SHELL_BIN" >"$d/shell.log" 2>&1 & shell_pid=$!

ok=0
for _ in $(seq 120); do
  kill -0 "$shell_pid" 2>/dev/null || { echo "shell exited early:"; tail -30 "$d/shell.log"; exit 1; }
  case "$("$SHELL_BIN" ipc call picker emoji 2>/dev/null)" in ok|no-screen) ok=1; break;; esac
  sleep 1
done
[ $ok = 1 ] || { echo "picker IPC never answered ok:"; tail -30 "$d/shell.log"; exit 1; }

for fn in clipboard clipboardDelete emoji; do
  r=$("$SHELL_BIN" ipc call picker "$fn" 2>&1)
  case "$r" in ok|no-screen) ;; *) echo "picker $fn returned '$r'"; exit 1;; esac
done
kill -0 "$shell_pid" 2>/dev/null || { echo "shell died after picker calls:"; tail -30 "$d/shell.log"; exit 1; }
# Warnings from this fork's own code (pickers, emoji index, clipboard) are failures; upstream noise is not.
if grep -E "Pickers\.qml|Clipboard\.qml|EmojiItem|ClipboardItem|emojiindex" "$d/shell.log" | grep -iE "warn|error|fail"; then
  echo "problems in the fork's picker code (see above)"; exit 1
fi
echo "smoke test passed"
