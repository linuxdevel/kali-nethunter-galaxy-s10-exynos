#!/system/bin/sh
# Turn monitor mode OFF and give normal Wi-Fi back.
#
# >>> RUN THIS IN THE NetHunter Terminal "AndroidSu" TAB, *NOT* the "Kali" tab. <<<
#
#     sh /sdcard/nethunter-scripts/monitor-off.sh
export PATH="/system/bin:/system/xbin:$PATH"

if ! command -v nexutil >/dev/null 2>&1 || ! command -v svc >/dev/null 2>&1; then
  echo "ERROR: 'svc' / 'nexutil' not found."
  echo ">>> You are probably in the Kali tab. Switch to the AndroidSu tab and run it again. <<<"
  exit 1
fi

nexutil -m0 2>/dev/null
svc wifi enable
echo "Monitor mode OFF, Wi-Fi back ON."
echo "If scans later come up empty after many on/off cycles: run this, wait ~10 s,"
echo "then start monitor mode again from a clean 'Wi-Fi ON' state."
