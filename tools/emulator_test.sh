#!/usr/bin/env bash
# Installs the APK on a running emulator shaped like a Hot 60i screen, taps Play solo,
# plays for a while and fails if the app dies.
set -u
APK=$1
PKG=com.infinitystudios.room404
OUT=${2:-emulator-out}
mkdir -p "$OUT"
# why Android restarted or closed the screen, reported as one note on the run
why() {
	adb shell cmd overlay list | grep '\[x\]' > "$OUT/overlays-after.txt"
	local events overlays
	events=$(adb logcat -b events -d | grep -E "configuration_changed|wm_relaunch|wm_on_destroy|am_crash|am_anr|am_proc_died.*room404" | cut -c1-200 | tail -12 | awk '{printf "%s%%0A", $0}')
	overlays=$(diff "$OUT/overlays-before.txt" "$OUT/overlays-after.txt" | grep '^[<>]' | tr '\n' ' ')
	echo "::notice title=android::overlays changed: ${overlays:-none}%0A$events"
}
fail() {
	why
	echo "::error::$1"
	adb logcat -d > "$OUT/logcat.txt"
	# what Android did to the app around the launch, then the crash details
	grep -E "ActivityTaskManager|ActivityManager|WindowManager|OverlayManager|[Cc]onfiguration|[Rr]elaunch|room404|GodotActivity" "$OUT/logcat.txt" | grep -B25 -A15 -m3 -E "room404|GodotActivity" | cut -c1-250 | head -90
	grep -E "TRACE|godot|FATAL|SIG|DEBUG" "$OUT/logcat.txt" | cut -c1-250 | tail -60
	exit 1
}
alive() { [ -n "$(adb shell pidof $PKG | tr -d '\r')" ]; }
wait_log() { for _ in $(seq 1 "$2"); do adb logcat -d | grep -q "$1" && return 0; sleep 1; done; return 1; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }

sleep 20
adb shell wm size 720x1600
adb shell wm density 320
adb shell settings put secure immersive_mode_confirmations confirmed
# an incremental install lets the app start while it is still being copied, and Android
# restarts the screen when the copy finishes. A phone installing an APK file never does that.
adb install --no-incremental -r "$APK" || fail "install failed"
adb shell cmd overlay list | grep '\[x\]' > "$OUT/overlays-before.txt"
adb logcat -c
adb logcat -b events -c
launch() { adb logcat -c; adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null; }
launch
wait_log "UI solo" 120 || fail "menu never appeared"
sleep 15
# A brand-new virtual phone is still installing system resources, and Android restarts whatever
# is on screen when they change (reason 80000000). Launch once more; twice in a row is a failure.
if ! alive && adb logcat -b events -d | grep -q "wm_relaunch_resume_activity.*room404.*,80000000\]"; then
	why
	echo "::warning::Android restarted the first launch while changing system resources; launched again"
	adb logcat -b events -c
	launch
	wait_log "UI solo" 120 || fail "menu never appeared on the second launch"
	sleep 15
fi
alive || fail "app closed while sitting at the menu"
shot menu
read -r X Y < <(adb logcat -d | grep -o "UI solo [0-9]* [0-9]*" | tail -1 | awk '{print $3, $4}')
adb shell input tap "$X" "$Y"
wait_log "TRACE .* world:running" 180 || fail "game did not start after tapping Play solo"
sleep 8
alive || fail "app died after entering the game"
shot start
# walk forward with the left stick, then look around with the right side
adb shell input swipe 250 560 250 420 2500
adb shell input swipe 1100 300 1350 300 600
sleep 3
shot walked
alive || fail "app died while moving"
# stay in the world long enough for every looping sound to wrap several times
sleep 45
alive || fail "app died while standing in the game"
# Back button must pause, not quit
adb shell input keyevent KEYCODE_BACK
sleep 3
alive || fail "Back button closed the app"
shot pause
# home and return
adb shell input keyevent KEYCODE_HOME
sleep 3
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 5
alive || fail "app died after returning from the home screen"
shot resumed
adb logcat -d > "$OUT/logcat.txt"
why
if grep -E "SCRIPT ERROR|FATAL EXCEPTION|Fatal signal|Program linking failed" "$OUT/logcat.txt"; then fail "errors in the Android log"; fi
grep -o "TRACE .*" "$OUT/logcat.txt" | while read -r line; do echo "::notice title=emulator::$line"; done
echo "::notice title=emulator::memory $(adb shell dumpsys meminfo $PKG | grep -E 'TOTAL PSS|TOTAL:' | head -1 | tr -s ' ')"
