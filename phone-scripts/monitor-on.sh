#!/system/bin/sh
# Turn ON monitor mode on the S10's built-in Wi-Fi (nexmon firmware patch).
#
# >>> RUN THIS IN THE NetHunter Terminal "AndroidSu" TAB, *NOT* the "Kali" tab. <<<
#     (It uses the Android tools svc + nexutil, which don't exist inside the Kali chroot.)
#
#     sh /sdcard/nethunter-scripts/monitor-on.sh
#
# Note: Wi-Fi internet is OFF while monitor mode is on.
export PATH="/system/bin:/system/xbin:$PATH"

if ! command -v nexutil >/dev/null 2>&1 || ! command -v svc >/dev/null 2>&1; then
  echo "ERROR: 'svc' / 'nexutil' not found."
  echo ">>> You are probably in the Kali tab. Switch to the AndroidSu tab and run it again. <<<"
  exit 1
fi

# Disconnect from any AP (monitor will NOT engage while associated), keep wlan0 up, wake the
# chip, then set monitor mode WITH RETRIES: the chip can runtime-suspend between calls, giving
# '__nex_driver_io: error'; a failed call wakes it, so the next attempt usually lands.
nexutil -m0 2>/dev/null
svc wifi disable
sleep 4
ifconfig wlan0 up
nexutil -V >/dev/null 2>&1        # force a driver I/O to wake the chip

ok=0
for n in 1 2 3 4 5 6 7 8 9 10; do
  nexutil -s0x613 -i -v2 2>/dev/null
  m="$(nexutil -m 2>/dev/null)"
  case "$m" in
    *-2147483646*|*"monitor: 1"*|*"monitor: 2"*) ok=1; break ;;
  esac
  sleep 1
done

echo "monitor state: ${m:-<no response>}"
if [ "$ok" = 1 ]; then
  echo "OK - wlan0 is in MONITOR mode."
else
  echo "NOT in monitor mode (got: ${m:-none})."
  echo "If it won't engage:"
  echo "  1) Make sure Wi-Fi is NOT connected to a network (forget networks or leave Wi-Fi OFF)."
  echo "  2) FULLY POWER THE PHONE OFF for ~10 s (a reboot alone may not reset the Wi-Fi chip), power on."
  echo "  3) Run this again WITHOUT connecting to Wi-Fi first."
  echo "(Monitor mode cannot engage while the chip is associated to an access point.)"
  exit 1
fi
echo
echo "Next, in the Kali tab:   export LD_PRELOAD=/lib/kalilibnexmon.so ; airodump-ng wlan0"
echo "Change channel (here):   nexutil -k6      (5 GHz: nexutil -k36/80)"
echo "Injection test:          nexutil -k8   then (Kali) aireplay-ng --test wlan0"
echo "Turn OFF again:          sh /sdcard/nethunter-scripts/monitor-off.sh"
