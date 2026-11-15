#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  --help|-h)
    printf '%s\n' 'TipStroke: draw in a resizable Android window.' \
      '  tipstroke          Launch the installed channel' \
      '  tipstroke --stop   Shut down this channel emulator' \
      '  tipstroke --help   Show this help' \
      'TIPSTROKE_EMULATOR_GPU=swiftshader selects software rendering.'
    exit 0 ;;
  ''|--stop) ;;
  *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
esac

: "${TIPSTROKE_SDK:?}" "${TIPSTROKE_APK:?}" "${TIPSTROKE_CHANNEL:?}"
case "$TIPSTROKE_CHANNEL" in
  stable) port=5572 ;;
  unstable) port=5574 ;;
  *) exit 2 ;;
esac
state="${XDG_DATA_HOME:-$HOME/.local/share}/tipstroke/$TIPSTROKE_CHANNEL"
mkdir -p "$state"
chmod 700 "$state"
export ANDROID_HOME="$TIPSTROKE_SDK" ANDROID_SDK_ROOT="$TIPSTROKE_SDK"
export ANDROID_USER_HOME="$state/android" ANDROID_AVD_HOME="$state/avd"
mkdir -p "$ANDROID_USER_HOME" "$ANDROID_AVD_HOME"
avd="TipStroke_$TIPSTROKE_CHANNEL"
serial="emulator-$port"
adb="$TIPSTROKE_SDK/platform-tools/adb"
emulator="$TIPSTROKE_SDK/emulator/emulator"
image="$TIPSTROKE_SDK/system-images/android-35/default/x86_64"

fail() {
  printf '%s\n' "$*" >&2
  notify-send --app-name=TipStroke --icon=tipstroke 'TipStroke could not start' "$*" 2>/dev/null || true
  exit 1
}
check_avd() {
  local running
  running=$("$adb" -s "$serial" emu avd name 2>/dev/null | head -n1 | tr -d '\r')
  [ "$running" = "$avd" ] || fail "Port $port belongs to another emulator ($running). Close it and try again."
}
if [ "${1:-}" = --stop ]; then
  if "$adb" -s "$serial" get-state >/dev/null 2>&1; then
    check_avd
    "$adb" -s "$serial" emu kill
  fi
  exit 0
fi

# Prevent concurrent first launches and two windows competing for one display.
exec 9>"$state/launcher.lock"
if ! flock -n 9; then
  notify-send --app-name=TipStroke 'TipStroke is already open' 2>/dev/null || true
  exit 0
fi
[ -r /dev/kvm ] && [ -w /dev/kvm ] || fail 'Android needs /dev/kvm access. Enable virtualization and add your user to the kvm group.'

exec > >(tee -a "$state/launcher.log") 2>&1
on_exit() {
  local exit_status=$?
  if [ "$exit_status" -ne 0 ]; then
    notify-send --app-name=TipStroke 'TipStroke failed' "See $state/launcher.log and emulator.log" 2>/dev/null || true
  fi
}
trap on_exit EXIT
if [ ! -f "$ANDROID_AVD_HOME/$avd.avd/config.ini" ]; then
  avdmanager=$(find "$TIPSTROKE_SDK/cmdline-tools" -path '*/bin/avdmanager' -print -quit)
  [ -n "$avdmanager" ] || fail 'The packaged SDK is missing avdmanager.'
  printf 'no\n' | "$avdmanager" create avd --name "$avd" \
    --package 'system-images;android-35;default;x86_64' --device pixel_tablet
fi

if ! "$adb" -s "$serial" get-state >/dev/null 2>&1; then
  # Refresh only the SDK location after Nix updates; never recreate user data.
  config="$ANDROID_AVD_HOME/$avd.avd/config.ini"
  sed -i '/^image.sysdir.1=/d' "$config"
  printf 'image.sysdir.1=%s/\n' "$image" >> "$config"
  export XDG_DATA_DIRS="/run/opengl-driver/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  nohup setsid "$emulator" -avd "$avd" -sysdir "$image" -port "$port" \
    -no-window -no-boot-anim -no-audio -gpu "${TIPSTROKE_EMULATOR_GPU:-host}" \
    </dev/null >"$state/emulator.log" 2>&1 9>&- &
fi
# Bound the entire wait, including adb's offline-device wait.
ready=false
deadline=$((SECONDS + 180))
while (( SECONDS < deadline )); do
  if [ "$(timeout 3 "$adb" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" = 1 ]; then
    ready=true
    break
  fi
  sleep 1
done
[ "$ready" = true ] || fail "Android did not boot. See $state/emulator.log."
check_avd

# Android checks the signing key; never uninstall automatically on a failure.
# Skip unchanged APKs, but check for app deletion inside the emulator as well.
installed=$(cat "$state/installed-apk" 2>/dev/null || true)
if [ "$installed" != "$TIPSTROKE_APK" ] || ! "$adb" -s "$serial" shell pm path dev.tipstroke.app | grep -q '^package:'; then
  "$adb" -s "$serial" install -r "$TIPSTROKE_APK" || fail 'APK update failed. Drawings were preserved; see launcher.log. An older locked build may require restoring a newer package.'
  printf '%s\n' "$TIPSTROKE_APK" > "$state/installed-apk"
fi
export ADB="$adb"
export SDL_APP_ID=tipstroke
export SDL_VIDEO_X11_WMCLASS=tipstroke SDL_VIDEO_WAYLAND_WMCLASS=tipstroke
scrcpy --serial="$serial" --new-display=1200x800/160 --flex-display \
  --start-app=dev.tipstroke.app --window-title="TipStroke ($TIPSTROKE_CHANNEL)" \
  --no-vd-system-decorations --no-vd-destroy-content \
  --display-ime-policy=local --no-audio --keep-active --video-bit-rate=16M
