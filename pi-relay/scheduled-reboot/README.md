# Scheduled TV reboot (optional, off by default)

`reboot-tv.sh` reboots the TV over adb and turns the screen off again afterwards. Nothing here is installed
or enabled by this repo. To use it on the Pi:

1. Install adb on the Pi (check the package version and its CVEs first).
2. Put the TV's adb address in `~/tvremote/scheduled-reboot/reboot.env`, one line: `TV_ADDR=<ip>:5555` (keep it out of git).
3. Copy the script to `~/tvremote/scheduled-reboot/` (a folder of its own inside the relay's), the two `.example` files to `~/.config/systemd/user/` without the
   `.example`, then `systemctl --user daemon-reload && systemctl --user enable --now tvreboot.timer`.

The timer runs at 05:00. The guard is locked after the reboot, so the viewing window has to be opened again.

The log is one file, `reboot.log`, next to the script: a block per run, newest on top, 30 days kept.
