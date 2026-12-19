#!/bin/bash
# Start Kismet on the Samsung S10 in Kali NetHunter.
# Run in the NetHunter Terminal **Kali** tab, as root:
#     sudo bash /sdcard/nethunter-scripts/kismet-start.sh [interface]
#
# IMPORTANT (tested 2026-12-19): Kismet CANNOT use the INTERNAL Wi-Fi (wlan0 / nexmon).
#   Kismet drives Wi-Fi via nl80211/netlink (it creates a 'wlan0mon' vif and sets monitor mode
#   that way). The nexmon firmware doesn't implement those calls, and the LD_PRELOAD shim only
#   covers the older ioctl path that airodump-ng/wifite/Hijacker use. Kismet fails with:
#       "failed to create monitor vif" / "failed to set mode ... Invalid argument".
#   -> For the INTERNAL chip use airodump-ng / wifite / Hijacker instead (they work).
#   -> For KISMET, plug in an EXTERNAL USB adapter (RTL8812AU/88x2BU/ATH9K_HTC via OTG) = wlan1.
#
# Usage:
#   sudo bash .../kismet-start.sh wlan1     # external adapter (works)
#   sudo bash .../kismet-start.sh           # no arg -> explains the internal-chip limitation
set -u

IFACE="${1:-}"

if ! command -v kismet >/dev/null 2>&1; then
  echo "ERROR: 'kismet' not found."
  echo ">>> Run this in the NetHunter Terminal 'Kali' tab (not AndroidSu). <<<"
  echo "    If it's genuinely missing: sudo apt update && sudo apt install -y kismet"
  exit 1
fi

if [ "$(id -u)" != 0 ]; then echo "[!] run as root:  sudo bash $0 $*"; exit 1; fi

if [ -z "$IFACE" ] || [ "$IFACE" = "wlan0" ]; then
  cat <<'EOF'
[!] Kismet does NOT work with the S10's INTERNAL Wi-Fi (wlan0 / nexmon).
    Kismet needs nl80211 monitor mode, which the nexmon firmware can't provide.

    For the internal chip, use one of these instead (they use the nexmon shim and DO work):
      AndroidSu:  sh /sdcard/nethunter-scripts/monitor-on.sh
      Kali:       export LD_PRELOAD=/lib/kalilibnexmon.so ; airodump-ng wlan0
      or the Hijacker app (GUI).

    To use KISMET, plug in an EXTERNAL USB Wi-Fi adapter via OTG and run, e.g.:
      sudo bash /sdcard/nethunter-scripts/kismet-start.sh wlan1
EOF
  # show any candidate external interfaces to help the user
  echo
  echo "Interfaces seen right now:"
  ip -o link show 2>/dev/null | awk -F': ' '{print "  "$2}' | grep -E 'wlan|wlx|wlp' || echo "  (none besides wlan0 - is the adapter plugged in / recognised?)"
  exit 1
fi

# External adapter: Kismet manages monitor mode + channel hopping itself (native, no shim).
echo "[+] Starting Kismet on external adapter '$IFACE' (native monitor mode + channel hop)."
echo "    Web UI: open http://localhost:2501 in the phone browser (or 'adb forward tcp:2501 tcp:2501' on the PC)."
exec kismet -c "$IFACE"
