#!/usr/bin/env bash
# Interactive step-by-step installer: Kali NetHunter on Samsung Galaxy S10 (SM-G973F / F/DS, Exynos).
# Tells you exactly which buttons to hold on the phone, waits until the phone is in the right mode,
# and runs the PC-side commands (heimdall / adb) for you.
#
# Usage:
#   ./install-phone.sh            start at step 1 (or continue where you stopped)
#   ./install-phone.sh 6          start at step 6
#   ./install-phone.sh list       show the steps
#   ./install-phone.sh recover    EMERGENCY: reflash the clean boot over USB if the phone only
#                                 boots into Download mode (undoes a bad Magisk/kernel patch)
#
# Requires: adb, heimdall (sudo apt install adb heimdall-flash) and ./files from ./download.sh
#
# WHAT WE LEARNED doing this for real (baked into the steps below):
#  * Magisk 28.1 (the Kali guide's version) CANNOT boot on LineageOS 23.2 / Android 16 – it just
#    drops to Download mode. We use current Magisk (31.1) and root by patching boot.img IN THE
#    MAGISK APP, then flashing that patched boot with heimdall. Far more reliable than the
#    recovery "sideload Magisk.zip" method, and trivially recoverable over USB.
#  * You can reach Download/Recovery over USB (adb reboot download / recovery) – no button timing.
#  * "Signature verification failed" in recovery is NORMAL and safe – always choose Yes.
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
F="$DIR/files"
WORK="$F/_work"; mkdir -p "$WORK"
PROGRESS="$DIR/.progress"

# ---------- pretty output ----------
B=$'\e[1m'; R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
say()   { printf '%s\n' "$*"; }
info()  { printf '%s\n' "${C}$*${N}"; }
ok()    { printf '%s\n' "${G}✔ $*${N}"; }
warn()  { printf '%s\n' "${Y}⚠ $*${N}"; }
err()   { printf '%s\n' "${R}✘ $*${N}"; }
title() { printf '\n%s\n\n' "${B}${C}══════ STEP $1: $2 ══════${N}"; echo "$1" > "$PROGRESS"; }
phone() { printf '%s\n' "  ${B}📱 PHONE:${N} $*"; }
keys()  { printf '%s\n' "  ${B}${Y}⌨  BUTTONS: $*${N}"; }
enter() { read -rp "  ${B}→ Press ENTER when done${1:+ ($1)}...${N} " _; }
yesno() { local a; read -rp "  ${B}? $1 [y/N] ${N}" a; [[ "$a" =~ ^[YyJj] ]]; }

buttons_help() {
cat <<EOF
  ${B}S10 buttons:${N}  LEFT side = Volume Up (top), Volume Down, then Bixby (lowest)
                RIGHT side = Power
  ${B}Key combos (phone must be OFF first):${N}
    Download mode : hold ${B}Volume Down + Bixby${N}, THEN plug in the USB cable (keep holding)
    Recovery      : hold ${B}Volume Up + Bixby + Power${N}; release POWER the instant the screen
                    lights up, keep holding Volume Up + Bixby until the recovery menu shows
    Force restart : hold ${B}Volume Down + Power${N} ~7 s (release everything when screen goes black)
  ${B}Tip:${N} once Android is up you rarely need these – 'adb reboot recovery' and
       'adb reboot download' do it over USB with no timing.
EOF
}

# ---------- files ----------
pick() { ls -1 "$F"/$1 2>/dev/null | sort | tail -1; }
ROM=$(pick 'lineage-23.2-*-nightly-beyond1lte-signed.zip')
GAPPS=$(pick 'MindTheGapps-16.0.0-arm64-*.zip')
MAGISK_APK=$(pick 'Magisk-v*.apk')
NH=$(pick 'kali-nethunter-*-beyond1lte-los-sixteen-full.zip')
RECOVERY="$F/recovery.img"
VBMETA="$F/vbmeta.img"
BOOT="$F/boot.img"
OVERLAYFS="$F/magisk-overlayfs-release.zip"
NEXMON="$F/nexmon-s10.zip"
LIBNEX="$F/kalilibnexmon.so"
SPLASH="$F/G97X_Splash_Screen_Changer_by_SoLdieR9312_splash.zip"
CHROOT=/data/local/nhsystem/kali-arm64   # path inside the phone

# ---------- waiting / mode helpers ----------
adb_state() { adb get-state 2>/dev/null || true; }

wait_adb() {   # $1 = wanted state(s) e.g. "device" or "sideload"
  local want="$1" s shown=0
  info "  Waiting for the phone in '$want' mode (Ctrl+C to abort)..."
  while :; do
    s=$(adb_state)
    [[ " $want " == *" $s "* ]] && { ok "Phone found ($s)"; return 0; }
    # Only nag about the USB-debugging popup when we actually want booted Android
    if [[ "$want" == *device* ]] && adb devices 2>/dev/null | grep -q unauthorized && (( shown==0 )); then
      phone "On the phone tap ${B}Allow${N} on 'Allow USB debugging?' (tick 'Always allow from this computer')."; shown=1
    fi
    sleep 2
  done
}

wait_heimdall() {
  info "  Waiting for the phone in Download mode (Ctrl+C to abort)..."
  until timeout 4 heimdall detect >/dev/null 2>&1; do sleep 2; done
  ok "Phone in Download mode detected"
}

reboot_to_download() {
  if [[ "$(adb_state)" == "device" ]]; then
    info "  Sending the phone to Download mode over USB..."
    adb reboot download
    phone "If a blue warning screen asks to continue: press ${B}Volume Up${N} once."
  else
    phone "Power the phone OFF."
    keys  "Hold ${B}Volume Down + Bixby${N}${Y}, then plug in the USB cable (keep holding) → warning screen → press ${B}Volume Up${N}${Y} once."
  fi
  wait_heimdall
}

reboot_to_recovery() {
  if [[ "$(adb_state)" == "device" ]]; then
    info "  Sending the phone to recovery over USB..."
    adb reboot recovery
  else
    phone "Power the phone OFF."
    keys  "Hold ${B}Volume Up + Bixby + Power${N}${Y}; release POWER when the screen lights up, keep holding the other two until the LineageOS recovery menu shows."
  fi
  enter "the LineageOS recovery menu is on screen"
}

sideload() {   # $1 = file  — assumes phone is at the recovery main menu
  local f="$1"
  phone "At the recovery main menu, choose ${B}Apply update${N} → ${B}Apply from ADB${N} (Volume = move, Power = select)."
  wait_adb sideload
  info "  Sending $(basename "$f") ($(du -h "$f" | cut -f1)) ..."
  adb -d sideload "$f"
  say ""
  warn "adb often prints an error or stops near 47% even on success – ${B}the phone screen is what counts.${N}"
  phone "${B}'Signature verification failed – Install anyway?'${N} is NORMAL and safe → choose ${B}Yes${N} (Volume Down to select, Power to confirm)."
  phone "Wait for ${B}'Install completed with status 0'${N} (or 'Script succeeded')."
  yesno "Did the phone report success?" || { err "Stop here. Resume later: ./install-phone.sh $(cat "$PROGRESS")"; exit 1; }
}

watch_boot() {   # waits for the phone to finish rebooting; echoes where it landed
  local i s
  for i in $(seq 1 80); do
    s=$(adb_state)
    [[ "$s" == device ]] && { ok "Phone booted into Android"; return 0; }
    if lsusb 2>/dev/null | grep -qi 'Download mode'; then
      printf '\r  %s' "${R}... DROPPED TO DOWNLOAD MODE (boot failed)       ${N}"
    else
      printf '\r  %s' "${C}... booting (${i}0s)        ${N}"
    fi
    sleep 3
  done
  echo; return 1
}

su_ok() { adb shell 'echo id | su' 2>/dev/null | grep -q 'uid=0'; }

recover_clean_boot() {
  err "The phone isn't booting – restoring the clean boot image over USB."
  [[ -s "$BOOT" ]] || { err "Missing $BOOT (run ./download.sh)"; exit 1; }
  reboot_to_download
  heimdall flash --BOOT "$BOOT" || { err "heimdall failed"; exit 1; }
  ok "Clean boot restored. The phone is rebooting (unrooted LineageOS)."
}

# Report an optional file: present -> ok, missing -> warn (never fatal).
optfile() { [[ -n "$1" && -s "$1" ]] && ok "$(basename "$1")  ($2)" || warn "optional file missing ($2) – run ./download.sh if you want that step"; }

# ======================================================================
step1() { title 1 "Checks before we start"
  buttons_help; echo
  local miss=0
  for t in adb heimdall; do command -v "$t" >/dev/null || { err "$t not installed (sudo apt install adb heimdall-flash)"; miss=1; }; done

  info "Required files:"
  for f in "$ROM" "$RECOVERY" "$VBMETA" "$BOOT" "$MAGISK_APK" "$NH"; do
    [[ -n "$f" && -s "$f" ]] && ok "$(basename "$f")" || { err "Missing: ${f:-<file>} – run ./download.sh"; miss=1; }
  done

  info "Optional files (only needed for the step shown):"
  optfile "$GAPPS"     "step 4 – Google apps"
  optfile "$OVERLAYFS" "step 8 – /system writable"
  optfile "$NEXMON"    "step 8 – Wi-Fi monitor/injection"
  optfile "$LIBNEX"    "step 8 – nexmon LD_PRELOAD lib"
  optfile "$SPLASH"    "step 9 – custom splash"

  ((miss)) && { err "Required tools/files missing (see above). Fix them, then re-run."; exit 1; }

  # Integrity: re-verify SHA256 of every file present against what download.sh recorded.
  if [[ -n "${SKIP_SHA:-}" ]]; then
    warn "SHA256 verification skipped (SKIP_SHA is set)."
  elif [[ -s "$F/SHA256SUMS.local" ]]; then
    info "Verifying SHA256 of downloaded files (set SKIP_SHA=1 to skip)..."
    local sout
    sout=$( cd "$F" && while read -r h p; do [[ -s "$p" ]] && printf '%s  %s\n' "$h" "$p"; done < SHA256SUMS.local | sha256sum -c - 2>&1 )
    if printf '%s\n' "$sout" | grep -q ': FAILED'; then
      err "Checksum mismatch – a file is corrupt or incomplete. Re-run ./download.sh:"
      printf '%s\n' "$sout" | grep ': FAILED' | sed 's/^/     /'
      exit 1
    fi
    ok "All downloaded files present match their SHA256 checksums."
  else
    warn "files/SHA256SUMS.local not found – skipping integrity check (re-run ./download.sh to create it)."
  fi
  echo
  warn "${B}EVERYTHING ON THE PHONE WILL BE ERASED.${N}${Y} Back up photos, contacts, 2FA apps, WhatsApp, etc. NOW."
  warn "Unlocking trips Knox permanently (Samsung Pay / Secure Folder / Samsung Pass stop working for good)."
  warn "Remove your Google + Samsung accounts from the phone first (avoids an FRP lock after the wipe)."
  say  "  • Charge to at least 60 %.   • Use a real USB DATA cable, directly into the PC (no hub)."
  say  "  • Model must be ${B}SM-G973F${N} / SM-G973F/DS (Settings → About phone)."
  enter
}

step2() { title 2 "Unlock the bootloader (OEM unlock)"
  if yesno "Is the bootloader ALREADY unlocked (Developer options shows 'Bootloader is already unlocked')?"; then
    ok "Skipping the unlock."; return; fi
  phone "Settings → About phone → Software information → tap ${B}Build number${N} 7× (enter PIN if asked)."
  phone "Settings → Developer options → turn ${B}OEM unlocking${N} ON."
  say   "     (Missing? Connect to Wi-Fi, set Date/time automatic OFF and the date back ~10 days,"
  say   "      turn software auto-update OFF, reboot, check again. On some firmwares it needs 7 days.)"
  enter "OEM unlocking is ON"
  echo
  phone "Power the phone OFF completely."
  enter "phone is off (screen black)"
  keys  "Hold ${B}Volume Down + Bixby${N}${Y}, then plug in the USB cable (keep holding) → blue warning screen."
  keys  "${B}LONG-press Volume Up${N}${Y} (2–3 s) → 'Unlock bootloader?' → press ${B}Volume Up${N}${Y} again to confirm. ${R}THIS WIPES THE PHONE.${N}"
  say   "  It resets and reboots (can take minutes / several reboots)."
  enter "phone reached the Samsung 'Welcome / Start' SETUP screen (not just the SAMSUNG logo)"
  phone "Run setup quickly (skip accounts). ${B}Connect to Wi-Fi.${N}"
  phone "Build number ×7 again → Developer options → confirm it says ${B}'Bootloader is already unlocked'${N}."
  phone "If OEM unlocking is a switch again, turn it ON."
  enter
}

step3() { title 3 "Flash Lineage Recovery + vbmeta (heimdall)"
  phone "Power the phone OFF. Unplug the USB cable."
  enter "phone is off"
  keys  "Hold ${B}Volume Down + Bixby${N}${Y}, then plug in the USB cable (keep holding) → warning screen → ${B}Volume Up${N}${Y} once = Continue → 'Downloading…' screen."
  wait_heimdall
  echo
  warn "The moment flashing ends you must go ${B}straight to recovery${N}${Y}. If Android boots, Samsung restores its own recovery."
  say   "  Read this BEFORE pressing Enter:"
  keys  "1) Hold ${B}Volume Down + Power${N}${Y} ~7 s until the screen goes ${B}black${N}${Y}."
  keys  "2) The INSTANT it's black, switch to ${B}Volume Up + Bixby + Power${N}${Y}; release POWER when the screen lights up, keep the other two."
  keys  "3) Release when ${B}Lineage Recovery${N}${Y} appears."
  enter "ready to flash"
  info  "  heimdall flash --RECOVERY recovery.img --VBMETA vbmeta.img --no-reboot"
  heimdall flash --RECOVERY "$RECOVERY" --VBMETA "$VBMETA" --no-reboot \
    || { err "heimdall failed. Try another cable/port, re-enter Download mode, then: ./install-phone.sh 3"; exit 1; }
  ok "Recovery + vbmeta flashed"
  keys  "NOW do the black→recovery dance from above."
  yesno "Do you see Lineage Recovery?" || { warn "If Android booted instead, recovery was overwritten. Redo: ./install-phone.sh 3"; exit 1; }
}

step4() { title 4 "Wipe + install LineageOS 23.2 (+ Google apps)"
  phone "In recovery: ${B}Factory reset${N} → ${B}Format data / factory reset${N} → ${B}Format data${N} (confirm)."
  enter "format finished"
  phone "Back to the recovery main menu."
  sideload "$ROM"
  if [[ -n "$GAPPS" ]] && yesno "Install Google apps / Play Store (MindTheGapps)?"; then
    phone "If asked ${B}'reboot to recovery to install add-ons?'${N} → ${B}Yes${N}, then back at the main menu continue."
    sideload "$GAPPS"
  fi
  phone "Back → ${B}Reboot system now${N}. First boot takes a few minutes."
  enter "LineageOS has started (setup screen)"
}

step5() { title 5 "Set up LineageOS + enable USB debugging"
  phone "Finish setup and ${B}connect to Wi-Fi${N}."
  phone "Settings → About phone → tap ${B}Build number${N} 7×."
  phone "Settings → System → Developer options → turn on ${B}USB debugging${N}."
  phone "Keep the USB cable connected."
  phone "Plug in / leave connected → on the 'Allow USB debugging?' popup tick ${B}Always allow${N} → ${B}Allow${N}."
  wait_adb device
  ok "Android $(adb shell getprop ro.build.version.release | tr -d '\r'), LineageOS $(adb shell getprop ro.lineage.version | tr -d '\r')"
  warn "Leave the cable connected from here on – the next steps drive the phone over USB."
}

step6() { title 6 "Root with Magisk (patch boot image, flash via heimdall)"
  wait_adb device
  info "  Installing the Magisk app ($(basename "$MAGISK_APK"))..."
  adb install -r "$MAGISK_APK" 2>&1 | tail -1
  info "  Copying the clean boot.img to the phone..."
  adb push "$BOOT" /sdcard/Download/boot.img >/dev/null && ok "boot.img → /sdcard/Download/"
  echo
  phone "Open the ${B}Magisk${N} app. If 'Requires additional setup' pops up → tap ${B}Cancel${N}."
  phone "Top, next to Magisk → ${B}Install${N} → ${B}Select and Patch a File${N}."
  phone "Browse to ${B}Download${N} → pick ${B}boot.img${N} → ${B}Let's Go${N}. Wait for ${B}'All done!'${N}."
  enter "Magisk finished patching"
  local patched
  patched=$(adb shell ls -t /sdcard/Download/ 2>/dev/null | tr -d '\r' | grep -i 'magisk_patched' | head -1)
  [[ -n "$patched" ]] || { err "No magisk_patched image found in Download. Did the patch finish?"; exit 1; }
  info "  Pulling $patched ..."
  adb pull "/sdcard/Download/$patched" "$WORK/magisk_patched.img" >/dev/null && ok "pulled"
  reboot_to_download
  info "  heimdall flash --BOOT magisk_patched.img"
  heimdall flash --BOOT "$WORK/magisk_patched.img" || { err "heimdall failed"; exit 1; }
  if ! watch_boot; then
    recover_clean_boot
    err "The Magisk-patched boot did not boot. The clean boot is restored so the phone works."
    err "Most likely the Magisk version is wrong for this Android build. Get the newest Magisk APK into ./files and retry: ./install-phone.sh 6"
    exit 1
  fi
  wait_adb device
  info "  Verifying root (a Magisk 'Superuser request' may pop up on the phone → tap Grant)..."
  for _ in 1 2 3 4 5; do su_ok && break; sleep 3; done
  if su_ok; then ok "Root works – Magisk $(adb shell magisk -v | tr -d '\r')"
  else warn "Couldn't confirm root over adb yet. Open Magisk (should say 'Installed: <ver>'); grant Shell in Superuser."; yesno "Continue anyway?" || exit 1; fi
}

step7() { title 7 "Install Kali NetHunter (Magisk module)"
  wait_adb device
  info "  Copying $(basename "$NH") ($(du -h "$NH" | cut -f1)) to the phone..."
  adb push "$NH" /sdcard/ >/dev/null && ok "copied to /sdcard/"
  echo
  phone "Keep it plugged in and the screen on (install takes ~5–20 min)."
  phone "Magisk → ${B}Modules${N} → ${B}Install from storage${N} → pick ${B}$(basename "$NH")${N}."
  phone "The NetHunter kernel is INSIDE this zip – don't flash a kernel separately."
  phone "Wait for ${B}'- Done'${N} / the Reboot button. ${B}Don't tap Reboot yet.${N}"
  enter "Magisk shows Done"
  info "  Rebooting over USB and watching..."
  adb reboot
  if ! watch_boot; then recover_clean_boot; err "NetHunter broke the boot; clean boot restored. Re-check versions, then retry: ./install-phone.sh 7"; exit 1; fi
  wait_adb device
  ok "Kernel: $(adb shell 'su -c "uname -r"' 2>/dev/null | tr -d '\r')"
  echo
  phone "Open the ${B}NetHunter${N} app → ${B}Grant${N} root (Magisk popup) and allow all permissions."
  warn "If it says ${B}'no busybox detected'${N}: close the app fully and reopen it (first-launch timing)."
  info "  (Force-stopping the NetHunter app now so it re-checks busybox on next open.)"
  adb shell am force-stop com.offsec.nethunter 2>/dev/null
  phone "Reopen NetHunter → ☰ → ${B}Kali Chroot Manager${N} (chroot is already installed – just ${B}Start${N} it)."
  phone "NetHunter Terminal → ${B}Kali${N} → run: ${B}apt update && apt full-upgrade -y${N}"
  enter
  adb shell rm -f "/sdcard/$(basename "$NH")" 2>/dev/null && ok "Removed the 2 GB installer zip from the phone"
}

step8() { title 8 "Optional: Magisk Overlayfs + Nexmon (internal Wi-Fi monitor/injection)"
  wait_adb device
  if yesno "Install Magisk Overlayfs (makes /system writable)?"; then
    if [[ ! -s "$OVERLAYFS" ]]; then
      err "Missing $(basename "$OVERLAYFS") – run ./download.sh. Skipping overlayfs."
    else
    adb push "$OVERLAYFS" /sdcard/ >/dev/null
    phone "Magisk → Modules → Install from storage → ${B}magisk-overlayfs-release.zip${N} → Done (don't reboot yet)."
    enter "Magisk shows Done"
    adb reboot; watch_boot || { recover_clean_boot; exit 1; }; wait_adb device
    fi
  fi
  if yesno "Install Nexmon (monitor mode + injection on the built-in Wi-Fi)?"; then
    if [[ ! -s "$NEXMON" || ! -s "$LIBNEX" ]]; then
      err "Missing nexmon file(s) – run ./download.sh. Skipping nexmon."
      return 0
    fi
    adb push "$NEXMON" /sdcard/ >/dev/null
    adb push "$LIBNEX" /sdcard/ >/dev/null
    phone "Magisk → Modules → Install from storage → ${B}nexmon-s10.zip${N} → Done (don't reboot yet)."
    enter "Magisk shows Done"
    adb reboot; watch_boot || { recover_clean_boot; exit 1; }; wait_adb device
    # Root's mount namespace sees emulated storage at /data/media/0, not /sdcard.
    info "  Copying the nexmon library into the Kali chroot (both names)..."
    adb shell "su -c 'cp /data/media/0/kalilibnexmon.so $CHROOT/lib/kalilibnexmon.so; cp /data/media/0/kalilibnexmon.so $CHROOT/lib/libnexmonkali.so; chmod 644 $CHROOT/lib/*nexmon*.so; ls $CHROOT/lib/ | grep nexmon'" 2>&1 | tr -d '\r'
    if yesno "Test monitor mode now (briefly turns Wi-Fi off)?"; then
      info "  Enabling monitor mode..."
      adb shell "su -c 'svc wifi disable; sleep 5; ifconfig wlan0 up; nexutil -s0x613 -i -v2; sleep 1; echo RESULT:; nexutil -m'" 2>&1 | tr -d '\r'
      info "  Restoring Wi-Fi..."
      adb shell "su -c 'nexutil -m0; svc wifi enable'" >/dev/null
      say "  (monitor ON prints e.g. 'monitor: -2147483646')"
    fi
    info "  Copying helper scripts to /sdcard/nethunter-scripts/ ..."
    adb shell mkdir -p /sdcard/nethunter-scripts
    adb push "$DIR"/phone-scripts/. /sdcard/nethunter-scripts/ >/dev/null && ok "scripts copied"
    adb shell mkdir -p /sdcard/Hijacker/capture_files
    cat <<EOF

  ${B}Use monitor mode${N}
    NetHunter Terminal → ${B}AndroidSu${N}:  sh /sdcard/nethunter-scripts/monitor-on.sh
    NetHunter Terminal → ${B}Kali${N}:       export LD_PRELOAD=/lib/kalilibnexmon.so ; airodump-ng wlan0
    Channel (AndroidSu): nexutil -k6   (5 GHz: nexutil -k36/80)      Off: sh .../monitor-off.sh
    Kismet does NOT work on the internal chip (nexmon can't do nl80211 monitor mode).
           Use airodump-ng/wifite/Hijacker internally; for Kismet use an EXTERNAL adapter:
           (Kali) sudo bash .../kismet-start.sh wlan1

  ${R}${B}Does NOT work with the internal Wi-Fi:${N}
    airmon-ng (error -95), iw/iwconfig channel+mode → use nexutil / the scripts.
    ${B}wifite${N} (3.0.0) → fix it once, in the ${B}Kali${N} terminal:
        sudo bash /sdcard/nethunter-scripts/wifite-fix.sh
      then: sh .../monitor-on.sh (AndroidSu) ; LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0 (Kali)
    Evil Twin / WiFi Pumpkin need an external USB adapter (e.g. Alfa AC1200 via OTG).
EOF
    if yesno "Set up Hijacker too?"; then
      phone "NetHunter Store app → install ${B}Hijacker${N}. Open it once, grant root."
      phone "Hijacker → Settings: copy values from ${B}/sdcard/nethunter-scripts/hijacker-settings.txt${N} (STRAIGHT quotes only!)."
      say ""; sed 's/^/     /' "$DIR/phone-scripts/hijacker-settings.txt"; say ""
      enter
    fi
  fi
}

step9() { title 9 "Optional: remove the 'bootloader unlocked' warning screen"
  yesno "Flash the custom splash screen?" || return 0
  [[ -s "$SPLASH" ]] || { err "Missing $(basename "$SPLASH") – run ./download.sh. Skipping."; return 0; }
  reboot_to_recovery
  sideload "$SPLASH"
  say "  It reboots by itself when done."
}

finish() {
  echo done > "$PROGRESS"
  printf '\n%s\n' "${B}${G}🎉 Finished! Kali NetHunter is installed.${N}"
  cat <<EOF
  Reboot without buttons (Android up): ${B}adb reboot${N} / ${B}adb reboot recovery${N} / ${B}adb reboot download${N}
  Bootloop/Download-only after a module?  ${B}./install-phone.sh recover${N}
     (reflashes files/boot.img = clean, unrooted LineageOS, keeps your data)
  Manual button combos: run ${B}./install-phone.sh list${N} then see step 1, or the README.
EOF
}

STEPS=(step1 step2 step3 step4 step5 step6 step7 step8 step9)
NAMES=("Checks" "OEM unlock" "Flash recovery (heimdall)" "Install LineageOS + Gapps" "USB debugging" "Magisk root (patch boot)" "Kali NetHunter" "Optional: Overlayfs + Nexmon" "Optional: splash screen")

start=1
case "${1:-}" in
  list)    for i in "${!NAMES[@]}"; do echo "  $((i+1)). ${NAMES[$i]}"; done; exit 0 ;;
  recover) buttons_help; recover_clean_boot; watch_boot || true; exit 0 ;;
  ''|*[!0-9]*)
     if [[ -f "$PROGRESS" && "$(cat "$PROGRESS")" =~ ^[0-9]+$ ]]; then
       last=$(cat "$PROGRESS")
       yesno "Last time you reached step $last (${NAMES[$((last-1))]}). Continue from there?" && start=$last
     fi ;;
  *) start=$1 ;;
esac

trap 'echo; warn "Stopped. Resume with: ./install-phone.sh $(cat "$PROGRESS" 2>/dev/null || echo 1)"' INT
for ((i=start; i<=${#STEPS[@]}; i++)); do "${STEPS[$((i-1))]}"; done
finish
