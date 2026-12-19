#!/bin/bash
# Make wifite (3.0.0+) work with the S10's built-in Wi-Fi (nexmon) in Kali NetHunter.
#
# Run INSIDE the Kali chroot (NetHunter Terminal -> Kali):
#     sudo bash /sdcard/nethunter-scripts/wifite-fix.sh
#
# What it does:
#  1. installs/updates wifite
#  2. installs the nexmon library under BOTH names:
#       /lib/kalilibnexmon.so   (name used by the S10 guide / airodump)
#       /lib/libnexmonkali.so   (name the wifite patch looks for; without it the patch silently does nothing)
#  3. applies the wifite patch by apk0mix5900 (Kali forum thread 16587). Local copy of
#     wifite-nexmon_nh.sh from commit 0ec07cb, reviewed: it only backs up and edits wifite's airmon.py
#     and adds nexmon_nh.py. Undo: cp airmon.py.nexmon_nh.bak back over airmon.py.
#  4. checks the Wi-Fi driver name the patch depends on
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "[1/4] Installing wifite"
apt update && apt install -y wifite
wifite --version 2>/dev/null | head -1 || true

echo "[2/4] Installing the nexmon library"
SRC=""
for f in /lib/kalilibnexmon.so /lib/libnexmonkali.so "$HERE/kalilibnexmon.so" /sdcard/kalilibnexmon.so; do
  [ -s "$f" ] && { SRC="$f"; break; }
done
if [ -z "$SRC" ]; then
  echo "[!] kalilibnexmon.so not found. Copy it to /sdcard/ first (installer step 8)."; exit 1
fi
[ "$SRC" = /lib/kalilibnexmon.so ] || cp -f "$SRC" /lib/kalilibnexmon.so
cp -f /lib/kalilibnexmon.so /lib/libnexmonkali.so      # a real copy, not a symlink: the patch looks at the file name
chmod 644 /lib/kalilibnexmon.so /lib/libnexmonkali.so
echo "    /lib/kalilibnexmon.so and /lib/libnexmonkali.so are in place"

echo "[3/4] Applying the wifite nexmon patch"
bash "$HERE/wifite-nexmon_nh.sh"

echo "[4/4] Checking the Wi-Fi driver name"
DRV=$(basename "$(readlink /sys/class/net/wlan0/device/driver 2>/dev/null)" 2>/dev/null || true)
case "$DRV" in
  bcmsdh_sdmmc|dhd|brcmfmac) echo "    driver '$DRV' – supported by the patch ✔" ;;
  "") echo "    [!] couldn't read the wlan0 driver (is /sys mounted in the chroot?). If wifite still fails, send the output of:"
      echo "        ls -l /sys/class/net/wlan0/device/driver" ;;
  *)  echo "    [!] driver is '$DRV', which the patch does NOT recognise (it expects bcmsdh_sdmmc/dhd/brcmfmac)."
      echo "        Fix: sed -i \"s/_BCM = {/_BCM = {'$DRV', /\" /usr/lib/python3/dist-packages/wifite/tools/nexmon_nh.py" ;;
esac

cat <<'EOF'

Done. To use wifite:
  1) AndroidSu terminal:  sh /sdcard/nethunter-scripts/monitor-on.sh
  2) Kali terminal:       LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0
     (if it still fails, run with -vv and keep the log)

NOTE: a future 'apt upgrade' that updates wifite removes the patch. Then run this script again.
      Or keep wifite on the patched version:  apt-mark hold wifite
EOF
