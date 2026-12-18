#!/bin/sh
# Runs integration_test/ on Linux with its own data folder, D-Bus session and
# keyring, so that it never touches your notes or your saved passwords.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/data" "$work/run"
chmod 700 "$work/run"
# The private runtime folder keeps the desktop's own services out of the way;
# Wayland then needs the full path of its socket.
case "${WAYLAND_DISPLAY:-}" in
  '' | /*) ;;
  *) export WAYLAND_DISPLAY="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ;;
esac
export XDG_RUNTIME_DIR="$work/run" XDG_DATA_HOME="$work/data" GIO_USE_VFS=local
dbus-run-session -- sh -c '
  echo -n test | gnome-keyring-daemon --unlock --components=secrets \
    --control-directory="$1" >/dev/null
  flutter test integration_test -d linux' sh "$work/run"
