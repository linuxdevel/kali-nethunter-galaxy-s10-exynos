#!/usr/bin/env bash
# Downloads everything needed to install Kali NetHunter on a Samsung Galaxy S10
# (SM-G973F / SM-G973F/DS, Exynos 9820, codename "beyond1lte").
#
# Path: LineageOS 23.2 (Android 16) + Magisk 31.1 + official Kali NetHunter
#       2026.3 "beyond1lte-los-sixteen" image. These versions all match each other.
#
# IMPORTANT (learned the hard way): Magisk 28.1 (what the Kali guide says) CANNOT boot on this
# Android 16 build – it predates Android 16, so a patched boot just drops to Download mode.
# We use the current Magisk (31.1) and root by patching boot.img in the Magisk app, not by
# sideloading the Magisk zip in recovery. See README §7 and install-phone.sh step 6.
#
# Usage:  ./download.sh            -> downloads into ./files
#         ./download.sh --legacy   -> also grab the guide's original LOS 22.2 set (see README §10)
set -euo pipefail

DEST="$(cd "$(dirname "$0")" && pwd)/files"
mkdir -p "$DEST"
cd "$DEST"

# url | output filename | sha256 (empty = no published checksum)
LOS_DATE=20261218
LOS_BASE="https://mirrorbits.lineageos.org/full/beyond1lte/${LOS_DATE}"
GAPPS_TAG="MindTheGapps-16.0.0-arm64-20261023_034858"
V0LK3N="https://github.com/V0lk3n/nethunter_kernel_samsung_exynos9820/releases/download/nethunter-23.0"

FILES=(
  # --- ROM + recovery (official LineageOS, checksums from download.lineageos.org) ---
  "${LOS_BASE}/lineage-23.2-${LOS_DATE}-nightly-beyond1lte-signed.zip|lineage-23.2-${LOS_DATE}-nightly-beyond1lte-signed.zip|2d18f53462c2d074090cbf31a561f31fc4a7e8dd7223bd635e1b6c5a25cdabc9"
  "${LOS_BASE}/recovery.img|recovery.img|384c4712ccc231a0181122505b9d31ef6d2844672aecbc00a47791c84d552dc7"
  "${LOS_BASE}/vbmeta.img|vbmeta.img|94a3d08f32cf8cdd53ea1d83cf6a339f5df35774bfba5398344465cc3a3a4a3c"
  # --- Clean boot.img (same build as the ROM) – used to patch with Magisk, and to RECOVER a
  #     broken boot over USB with: heimdall flash --BOOT boot.img ---
  "${LOS_BASE}/boot.img|boot.img|1e8016a3fe055986811103ae8001fe48aefa364a4ff09bd604709eaf504ac8d0"
  # --- Google apps (optional, Android 16 build) ---
  "https://github.com/MindTheGapps/16.0.0-arm64/releases/download/${GAPPS_TAG}/${GAPPS_TAG}.zip|${GAPPS_TAG}.zip|"
  # --- Root: current Magisk (31.1). Kept as .apk so 'adb install' works directly. ---
  "https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk|Magisk-v31.1.apk|"
  # --- Kali NetHunter (official image, built for LineageOS 23.2 / Android 16) ---
  "https://kali.download/nethunter-images/current/kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip|kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip|126ae8772525e453b67aa4e65c89e3d1218a2762a3013ce30178bc76a974bc43"
  # --- Optional Magisk modules / extras from the S10 kernel maintainer ---
  "${V0LK3N}/magisk-overlayfs-release.zip|magisk-overlayfs-release.zip|"
  "${V0LK3N}/nexmon-s10.zip|nexmon-s10.zip|"
  "https://gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-kernels/-/raw/main/ten/angler-los/system/lib64/kalilibnexmon.so|kalilibnexmon.so|"
  "${V0LK3N}/G97X_Splash_Screen_Changer_by_SoLdieR9312_splash.zip|G97X_Splash_Screen_Changer_by_SoLdieR9312_splash.zip|"
)

if [[ "${1:-}" == "--legacy" ]]; then
  mkdir -p legacy-los22.2
  L="https://github.com/V0lk3n/nethunter_kernel_samsung_exynos9820/releases/download/nethunter-22.2"
  FILES+=(
    "${L}/lineage-22.2-20250627-nightly-beyond1lte-signed.zip|legacy-los22.2/lineage-22.2-20250627-nightly-beyond1lte-signed.zip|"
    "${L}/recovery.img|legacy-los22.2/recovery.img|"
    "${L}/vbmeta.img|legacy-los22.2/vbmeta.img|"
    "${L}/MindTheGapps-15.0.0-arm64-20250214_082511.zip|legacy-los22.2/MindTheGapps-15.0.0-arm64-20250214_082511.zip|"
    "${L}/kernel-nethunter-20250630_123952-beyond1lte-los-22.2-fifteen.zip|legacy-los22.2/kernel-nethunter-20250630_123952-beyond1lte-los-22.2-fifteen.zip|"
  )
fi

fail=0
for entry in "${FILES[@]}"; do
  IFS='|' read -r url out sum <<<"$entry"
  echo ">>> $out"
  curl -fL --retry 3 -C - -o "$out" "$url" || { echo "!!! download failed: $url"; fail=1; continue; }
  if [[ -n "$sum" ]]; then
    if echo "$sum  $out" | sha256sum -c --quiet -; then echo "    sha256 OK"; else echo "!!! CHECKSUM MISMATCH: $out"; fail=1; fi
  fi
done

# MindTheGapps publishes its own checksum file
curl -fsL "https://github.com/MindTheGapps/16.0.0-arm64/releases/download/${GAPPS_TAG}/${GAPPS_TAG}.zip.sha256sum" -o gapps.sha256 \
  && (sha256sum -c --quiet gapps.sha256 && echo "    MindTheGapps sha256 OK" || { echo "!!! MindTheGapps CHECKSUM MISMATCH"; fail=1; })

echo
sha256sum ./*.zip ./*.img ./*.so ./*.apk > SHA256SUMS.local 2>/dev/null
echo "Done. Files are in: $DEST"
[[ $fail -eq 0 ]] || { echo "Some downloads/checks FAILED – see messages above."; exit 1; }
