#!/bin/sh
# OPTIONAL and OFF by default: nothing in this repo runs it. Reboots the TV over adb, then puts the screen
# back to standby, because the TV comes up with the screen on. The TV is a small one (1.4 GB) and after
# weeks of uptime Netflix gets killed for lack of memory; a reboot clears that. The guard comes back locked
# after a reboot (by design), so the next viewing window has to be opened again from the phone.
#
# Each run adds one block to the TOP of reboot.log next to the script: the TV's memory just before the reboot
# (what had piled up) and after it, and whether the screen went off. Blocks older than 30 days are dropped.
#
# Needs: adb, and the TV's adb address in the environment (never written in this repo):
#   TV_ADDR=<ip>:5555 ./reboot-tv.sh
# Optional: ADB=/path/to/adb, LOG=/path/to/reboot.log
set -eu
: "${TV_ADDR:?set TV_ADDR to the TV's adb address, ip:5555}"
ADB=${ADB:-adb}
LOG=${LOG:-$(dirname "$0")/reboot.log}
KEEP_DAYS=30

# This run's lines go into BLOCK; when the script ends, however it ends, BLOCK is put above the old blocks.
# Every block starts with a "=== YYYY-MM-DD" line; the old ones kept are those from the last KEEP_DAYS days.
BLOCK=$(mktemp)
OLD=$(mktemp)
if [ -f "$LOG" ]; then
    cutoff=$(date -d "$KEEP_DAYS days ago" +%F)
    awk -v cutoff="$cutoff" '/^=== /{keep = ($2 >= cutoff)} keep' "$LOG" > "$OLD"
fi
trap 'echo >> "$BLOCK"; cat "$BLOCK" "$OLD" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; rm -f "$BLOCK" "$OLD"' EXIT
echo "=== $(date '+%F %T') reboot run" >> "$BLOCK"

log() { echo "$(date '+%F %T') $*" | tee -a "$BLOCK"; }
tv() { "$ADB" -s "$TV_ADDR" "$@"; }
awake() { tv shell dumpsys power | tr -d '\r' | grep -q 'mWakefulness=Awake'; }

# Memory as the TV sees it: status, free, compressed swap, uptime, and the five biggest processes.
memory() {
    log "memory $1:"
    {
        tv shell uptime | tr -d '\r'
        tv shell dumpsys meminfo | tr -d '\r' | grep -E 'Total RAM|Free RAM|Used RAM|ZRAM'
        tv shell dumpsys meminfo | tr -d '\r' | sed -n '/Total PSS by process/,/^$/p' | sed -n '2,6p'
    } 2>&1 | sed 's/^/    /' | tee -a "$BLOCK"
}

# Why Netflix last ended, newest first (Android keeps this across reboots; low memory, not responding, ...).
exits() {
    log "last Netflix exits:"
    { tv shell dumpsys activity exit-info com.netflix.ninja | tr -d '\r' |
        awk '/timestamp=/{sub(/.*timestamp=/,""); t=$1" "substr($2,1,8)}
             /reason=/ && t!=""{sub(/.*reason=/,""); r=$1" "$2}
             /importance=/ && t!=""{sub(/.*importance=/,""); print t, "reason", r, "importance", $1; t=""; if (++n==5) exit}'
    } 2>&1 | sed 's/^/    /' | tee -a "$BLOCK" || true
}

"$ADB" connect "$TV_ADDR" >/dev/null
exits
memory "before the reboot"
log "rebooting the TV"
tv reboot
sleep 20

# Wait for Android to say it has booted (up to 4 minutes).
i=0
while [ "$i" -lt 48 ]; do
    "$ADB" connect "$TV_ADDR" >/dev/null 2>&1 || true
    if [ "$(tv shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then break; fi
    i=$((i + 1)); sleep 5
done
[ "$i" -lt 48 ] || { log "the TV did not finish booting in time"; exit 1; }
log "booted; letting the apps settle"
sleep 45
memory "after the reboot"

if awake; then
    tv shell input keyevent KEYCODE_SLEEP
    sleep 5
    if awake; then
        log "KEYCODE_SLEEP did not turn the screen off; trying the power key"
        tv shell input keyevent KEYCODE_POWER
        sleep 5
    fi
fi
if awake; then log "the screen is still on"; exit 2; fi
log "done: the screen is off"
