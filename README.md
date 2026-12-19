# Kali NetHunter on Samsung Galaxy S10 (SM-G973F/DS) — local guide

Based on the official Kali guide
(https://www.kali.org/docs/nethunter/installing-nethunter-on-the-samsung-galaxy-s10/, updated 2026-04-11),
adjusted for the package problems listed below. **Checked by actually installing it end-to-end on 2026-12-19** —
the notes marked "TESTED" below are what really happened on the device, not just the guide's theory.

> **Exynos S10 only** (SM-G973F, F/DS, codename `beyond1lte`). Never use these files on a
> Snapdragon S10 (SM-G973U/W/N) or an S10e/S10+ — they have different codenames.
>
> **Everything on the phone gets wiped.** Back up first. Unlocking the bootloader trips Knox
> permanently (Samsung Pay / Secure Folder stop working for good).

---

## Using this repo

A Linux PC with a USB cable. The large firmware/ROM files are **not** in the repo (they're big and
belong to other projects); `download.sh` fetches and SHA256-verifies them from the official sources.

```bash
git clone <this-repo> s10 && cd s10
./download.sh            # downloads ROM/Gapps/Magisk/NetHunter/nexmon into ./files/ (~4 GB), verifies checksums
./install-phone.sh       # interactive, step-by-step; tells you exactly which buttons to hold
# ./install-phone.sh list        # show the steps
# ./install-phone.sh <n>         # jump to step n
# ./install-phone.sh recover     # reflash a clean boot.img if a flash goes wrong (keeps data)
```

Step 1 of `install-phone.sh` is a preflight check: it confirms `adb`/`heimdall` are installed, that the
required and optional files are present, and **re-verifies every downloaded file's SHA256** against the
`SHA256SUMS.local` that `download.sh` wrote (set `SKIP_SHA=1` to skip the hashing). It aborts before
touching the phone if anything is missing or corrupt.

**Requirements:** `adb` (Android platform-tools) and `heimdall` ≥ 2.1 on `PATH`; Samsung udev rules so
the device shows up in Download mode (on most distros `heimdall` installs them). No root/sudo needed if
udev rules are present. Tested with adb 1.0.41 and heimdall v2.1.0.

> **Reproducibility caveat — LineageOS nightlies expire.** `download.sh` pins a specific nightly
> (`LOS_DATE`) with checksums. After a few weeks that build is removed from the mirror and the download
> 404s. When it does, pick a current `beyond1lte` build from
> https://download.lineageos.org/devices/beyond1lte/builds and update `LOS_DATE` plus the ROM/`boot.img`/
> `recovery.img`/`vbmeta.img` SHA256 values in `download.sh`. Keep the LineageOS major version (23.x =
> Android 16) matched to the `…-los-sixteen-…` NetHunter image.

The `phone-scripts/` folder is pushed to the phone at `/sdcard/nethunter-scripts/` (the installer does this).
See `AGENTS.md` for notes aimed at AI coding assistants.

---

## 0. Known problems with the official guide (why this guide is different)

| # | Problem | What we do instead |
|---|---------|--------------------|
| 1 | **Version mismatch.** The guide installs **LineageOS 22.2 (Android 15)**, but the NetHunter zip Kali offers for download is now `kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip`, built for **LineageOS 23.2 (Android 16)**. If you mix them, the NetHunter kernel doesn't match the ROM. The usual result is a bootloop or broken Wi-Fi/modules. | Use **LineageOS 23.2** + the **sixteen** NetHunter image. They match. |
| 2 | **TESTED — Magisk 28.1 cannot boot on Android 16.** The guide says "use Magisk 28.1, avoid 29+", but 28.1 is from early 2025 and predates Android 16. On LineageOS 23.2 a 28.1-patched boot just **drops straight to Download mode** (looks like a brick; it isn't). That advice only held for the older LineageOS 22.2 (Android 15). | Use the **current Magisk (31.1 here)**, and **root by patching `boot.img` in the Magisk app** then flashing it with heimdall — *not* by sideloading the Magisk zip in recovery. See §7. |
| 3 | **PlayIntegrityFix v3.3** (`-inject-manual`) is an old copy and no longer passes Play Integrity. | Skipped. It's optional. If you need banking apps, get a current PIF fork yourself. |
| 4 | The guide's MindTheGapps (15.0.0) only works with Android 15. | Use MindTheGapps **16.0.0** arm64. |
| 5 | `kalilibnexmon.so` links to the `angler-los` folder (Nexus 6P). It's a generic LD_PRELOAD shim, so it usually works, but it isn't S10-specific. | Same file. If airodump shows no packets, see §9. |

| 6 | **wifite** (wifite2 3.0.0) doesn't work with nexmon: it can't switch to monitor mode and quits. *This is the "package that doesn't work" from the mobile_hacker0 Instagram post / blog.* | In the **Kali** terminal: `sudo bash /sdcard/nethunter-scripts/wifite-fix.sh`, then `LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0`. See "wifite fix" below. |
| 7 | `airmon-ng start wlan0` fails (error -95). `iw`/`iwconfig` can't set the channel, and `iwconfig` always shows `Mode:Managed`. | Use `nexutil -s0x613 -i -v2` (or `phone-scripts/monitor-on.sh`), `nexutil -k<ch>` and `nexutil -m`. |
| 8 | The Hijacker *Enable Monitor Mode* command in the official guide uses `==` and gets curly quotes when copied from a web page. Then it silently does nothing. | Use `phone-scripts/hijacker-settings.txt` (straight quotes, `=`). Create `/sdcard/Hijacker/capture_files`. |

Items 6–8 come from the blog post linked in the Instagram post (`nethunter.jpg`):
https://www.mobile-hacker.com/2026/12/17/install-kali-nethunter-on-a-samsung-s10-with-internal-wifi-injection/ · video https://youtu.be/TKHV6FRG36g
That post confirms the same setup used here: LineageOS 23.x + MindTheGapps 16 + the `…-los-sixteen-full.zip` NetHunter image installed as a Magisk module.
(It used Magisk 28.1 on an older LOS 23.0 build; on the newer 23.2/Android 16 nightly we tested, 28.1 won't boot — see row 2.)
It used `samloader flash` instead of heimdall (easier on Windows). On Linux, heimdall 2.1 works the same way. The author had to replug the cable several times before flashing started.

### What actually happened on 2026-12-19 (the real run)
Everything above worked, with these real-world notes:
- **Magisk 28.1 → Download-mode "brick".** Both recovery-sideload and app-patched 28.1 boots failed to boot. **Fix:** Magisk **31.1**, patch `boot.img` in the app, flash via heimdall → booted and rooted first try.
- **Recovering a non-booting phone is easy over USB:** `adb reboot download` (or buttons), then `heimdall flash --BOOT files/boot.img` (clean) or `files/magisk_patched.img` (rooted). `./install-phone.sh recover` automates the clean-boot restore. No data lost.
- **`adb reboot download` / `adb reboot recovery`** avoid all the button-timing pain once Android is up.
- **NetHunter "no busybox detected"** on first app launch = timing; busybox *is* installed (`/system/xbin/busybox`). Just force-close and reopen the app.
- **Internal Wi-Fi monitor mode works** (`nexutil -m` → `monitor: -2147483646`), tested live. Copy `kalilibnexmon.so` into the chroot from `/data/media/0/...` (root's mount namespace doesn't see `/sdcard`).

---

## 1. Tools on the PC (Ubuntu)

```bash
sudo apt install adb heimdall-flash git
adb version          # needs 34+
heimdall version     # needs 2.x (Ubuntu ships 2.1.0, the fork that works with newer Samsung bootloaders)
```

Optional, only to go back to stock Samsung firmware: **Odin4 for Linux**
(https://github.com/Adrilaw/OdinV4) plus firmware from https://www.sammobile.com/samsung/galaxy-s10/firmware/SM-G973F/.

USB: use a good data cable and a USB port directly on the PC (not a hub). If `heimdall detect` needs sudo,
run it with sudo, or add a udev rule for Samsung (vendor 04e8).

## 2. Download the files

```bash
cd ~/src/s10
chmod +x download.sh
./download.sh                # ~2 GB, saved to ./files, checks SHA256 where one is published
```

Files you get, and where each one goes:

| File | Where it goes | Step |
|------|---------------|------|
| `recovery.img`, `vbmeta.img` | flashed with **heimdall** in Download mode | 5 |
| `lineage-23.2-…-beyond1lte-signed.zip` | `adb sideload` in recovery | 6 |
| `MindTheGapps-16.0.0-arm64-….zip` (optional) | `adb sideload` in recovery | 6 |
| `boot.img` (clean) | patched in the Magisk app, flashed with heimdall (also the recovery image) | 7 |
| `Magisk-v31.1.apk` | `adb install` (the app), used to patch `boot.img` | 7 |
| `kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip` | `adb push` → `/sdcard/`, then Magisk module | 8 |
| `magisk-overlayfs-release.zip` (optional) | `adb push` → Magisk module | 9 |
| `nexmon-s10.zip` (optional, Wi-Fi monitor mode) | `adb push` → Magisk module | 9 |
| `kalilibnexmon.so` (optional) | copy into the Kali chroot `/lib/` | 9 |
| `G97X_Splash_…_splash.zip` (optional) | `adb sideload` in recovery | 10 |

> The LineageOS nightly date in `download.sh` (`LOS_DATE=20261218`) gets old fast. That's fine:
> any **23.2** nightly works. If the link disappears, get the newest build at
> https://download.lineageos.org/devices/beyond1lte/builds and update `LOS_DATE` and the three SHA256 values.

## ▶ Easiest: run the guided installer

```bash
cd ~/src/s10
./install-phone.sh          # walks you through steps 4–10 below, tells you which buttons to hold,
                            # waits for the phone, and runs heimdall/adb for you
./install-phone.sh list     # list the steps
./install-phone.sh 6        # jump to a step (it also remembers where you stopped)
```

The sections below are the same steps written out by hand, for reference.

## 3. (Optional, recommended) Flash stock firmware first

Do this if the phone is on an old or modified firmware. LineageOS needs the newest stock firmware
(Android 12, bootloader `…XXSGHWC1` or newer). Unzip the firmware and flash `BL`, `AP`, `CP` and
`CSC_…` (**not** `HOME_CSC`, so it wipes) with Odin4 in Download mode.

## 4. OEM unlock

1. Settings → About phone → Software information → tap **Build number** 7× (turns on Developer options).
2. Developer options → **OEM unlocking** → on.
   *If you don't see it:* connect to the internet, set the date back a few weeks, turn off automatic updates, reboot, and check again.
3. Power off. Hold **Vol− + Bixby** and plug in the USB cable → long-press **Vol+** → press **Vol+** again to confirm the unlock (this wipes the phone).
4. Let it boot and do the setup. Turn on Developer options again and check that **OEM unlocking** is greyed out with the text "Bootloader is already unlocked".
   Connect to Wi-Fi. If OEM unlocking shows up again after setup, turn it on again (KG/RMM state).

## 5. Flash recovery + vbmeta (Download mode)

Power off → hold **Vol− + Bixby** and plug in USB → press **Vol+** to continue.

```bash
cd ~/src/s10/files
heimdall print-pit --no-reboot        # quick connection test (optional)
heimdall flash --RECOVERY recovery.img --VBMETA vbmeta.img --no-reboot
```

**Important:** Don't let it boot Android now. Samsung would overwrite the custom recovery with the stock one.
Hold **Vol− + Power** for ~7 s to leave Download mode. As soon as the screen goes black, switch straight to
**Vol+ + Bixby + Power** and hold until Lineage Recovery shows up.

## 6. Install LineageOS (+ Gapps)

In Lineage Recovery:

1. **Factory reset → Format data/factory reset** → confirm.
2. Back → **Apply update → Apply from ADB**, then on the PC:
   ```bash
   adb devices                       # should show "sideload"
   adb -d sideload lineage-23.2-*-nightly-beyond1lte-signed.zip
   ```
   (The PC may stop at ~47% with "Total xfer: 1.00x". That's normal.)
3. Optional Gapps — the order matters: right after the ROM, without booting Android in between.
   **Apply update → Apply from ADB**:
   ```bash
   adb -d sideload MindTheGapps-16.0.0-arm64-*.zip
   ```
   "Signature verification failed – Install anyway?" → **Yes**. If it asks to reboot into recovery to install add-ons, say **Yes**.
4. **Reboot system now**. Do the setup, connect to Wi-Fi, turn on Developer options + **USB debugging**.
   Tip: Settings → System → Buttons → Power menu → **Advanced restart** makes it easy to reboot into recovery or Download mode.

## 7. Root with Magisk (patch boot.img — the method that actually boots)

**Do not sideload the Magisk zip in recovery, and do not use Magisk 28.1 on Android 16** — that produced a
non-booting phone (Download mode) in testing. Instead patch the clean `boot.img` with the current Magisk app:

1. Phone booted in LineageOS, USB debugging on. On the PC:
   ```bash
   cd ~/src/s10/files
   adb install -r Magisk-v31.1.apk            # installs the Magisk app
   adb push boot.img /sdcard/Download/boot.img
   ```
2. On the phone, open **Magisk**. If "Requires additional setup" pops up → **Cancel**.
   **Install → Select and Patch a File → Download/boot.img → Let's Go.** Wait for "All done!".
   It saves `Download/magisk_patched-XXXXX.img`.
3. Pull it and flash it (reboot to Download over USB — no buttons):
   ```bash
   adb pull /sdcard/Download/magisk_patched-*.img magisk_patched.img
   adb reboot download                         # blue warning screen? press Vol Up once
   heimdall flash --BOOT magisk_patched.img
   ```
4. Let it boot (no buttons). Verify root: `adb shell 'echo id | su'` → `uid=0(...) context=u:r:magisk:s0`
   (tap **Grant** on the Magisk popup if it appears). Magisk app should show **Installed: 31.1**.

**If it drops to Download mode instead of booting** (wrong Magisk version for the Android build): restore and retry:
```bash
heimdall flash --BOOT boot.img      # clean, bootable, unrooted — or: ../install-phone.sh recover
```
then get an even newer Magisk APK into `./files` and redo step 7.

## 8. Install Kali NetHunter

```bash
cd ~/src/s10/files
adb push kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip /sdcard/
```

Magisk → **Modules → Install from storage** → pick the zip → wait. It unpacks the Kali chroot
(several GB, takes a while; keep the screen on and the phone charged) → **Reboot**.

After the reboot: open the **NetHunter** app, give it root access + all permissions. Under *Kali Chroot Manager*,
check that the chroot is installed and start it. Open **NetHunter Terminal → Kali** and run:
```bash
apt update && apt full-upgrade
```

### Alternative: build the installer yourself (same as the official guide)
```bash
git clone https://gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-installer.git
cd kali-nethunter-installer && ./bootstrap.sh      # answer N, N
./build.py -k beyond1lte-los -16 -fs full          # -16 = LOS 23.x. Use -15 ONLY with LOS 22.2
```

## 9. Optional modules

**Magisk Overlayfs** (makes /system writable through overlay):
```bash
adb push magisk-overlayfs-release.zip /sdcard/
```
Magisk → Modules → Install from storage → reboot.

**Nexmon (monitor mode + injection on the built-in Wi-Fi):**
```bash
adb push nexmon-s10.zip /sdcard/
adb push kalilibnexmon.so /sdcard/
```
Magisk → Modules → Install from storage → `nexmon-s10.zip` → reboot.

Copy the library into the Kali chroot (from the **Kali** terminal in NetHunter):
```bash
cp /sdcard/kalilibnexmon.so /lib/kalilibnexmon.so
```

Start monitor mode (in the **Android** su terminal in NetHunter Terminal):
```bash
svc wifi disable
sleep 2
ifconfig wlan0 up
nexutil -s0x613 -i -v2
```
Use it (in the **Kali** terminal, run the export in every new window):
```bash
export LD_PRELOAD=/lib/kalilibnexmon.so
airodump-ng wlan0
```
5 GHz: change channel by hand in the Android terminal, e.g. `nexutil -k36/80`, `nexutil -k40/80`.

Turn it off:
```bash
nexutil -m0
svc wifi enable
```

Hijacker app settings:

| Setting | Value |
|---------|-------|
| Prefix | `LD_PRELOAD=/data/user/0/com.hijacker/files/lib/libnexmon.so` |
| Enable monitor mode | ``if [ `dumpsys wifi \| grep "Wi-Fi is" \| cut -d" " -f3` = "enabled" ]; then svc wifi disable; sleep 2; ifconfig wlan0 up; fi; nexutil -s0x613 -i -v2`` (straight quotes only; copy it from `phone-scripts/hijacker-settings.txt`) |
| Disable monitor mode | `nexutil -m0; svc wifi enable` |
| Start monitor mode on airodump start | ✅ |
| Band | Both |

**Getting monitor mode to actually engage (TESTED — the two things that trip people up):**
1. **The phone must NOT be connected to a Wi-Fi network.** Monitor mode will *not* engage while the chip is
   associated to an access point. Forget saved networks, or just leave Wi-Fi OFF, before starting monitor mode.
2. **If it won't engage / `nexutil` errors, fully POWER THE PHONE OFF for ~10 s** (not just reboot — that
   resets the Wi-Fi chip hardware), power on, and don't reconnect to Wi-Fi.
Then `monitor-on.sh` works. `nexutil -m` → `-2147483646` = ON, `-2147483648` = off, `__nex_driver_io: error`
= chip asleep (the script retries to beat this).

**Hijacker caught nothing?** Its default `Prefix` is `LD_PRELOAD=/vendor/lib/libfakeioctl.so`, which is **wrong for
the S10** — it must be `LD_PRELOAD=/data/user/0/com.hijacker/files/lib/libnexmon.so` (plus the monitor commands
from `phone-scripts/hijacker-settings.txt`). With that + rules 1–2 above, Hijacker finds 2.4 GHz APs.

**5 GHz:** the internal chip can't auto-hop to 5 GHz. Set the channel by hand (AndroidSu) while scanning:
`nexutil -k36/80` (also 40/44/48 low band, 149/153/157/161 high band), 80 MHz width. 2.4 GHz hops on its own.

Practical tips (from the mobile-hacker blog):
- Install Hijacker from the **NetHunter Store** and create `/sdcard/Hijacker/capture_files` first (the installer does this).
- Check monitor mode with `nexutil -m`, not `iwconfig`. Test injection with `nexutil -k8` (AndroidSu), then `aireplay-ng --test wlan0` (Kali, with LD_PRELOAD).
- One-tap option: NetHunter app → Custom Commands → "Start/Stop wlan0 in monitor mode".
- If scans come up empty after many on/off cycles: run `nexutil -m0; svc wifi enable`, wait ~10 s, and start again.
- No internet while monitor mode is on. Leave Hijacker with Back → Exit so it gives Wi-Fi back.
- Built-in Bluetooth (hci0), Proxmark3 over USB and USB Rubber Ducky/HID attacks worked. Evil Twin / WiFi Pumpkin need an external adapter.
- Only test networks and equipment you own or have permission to test.

### wifite fix (wifite 3.0.0 + nexmon)

Source: Kali forum thread https://forums.kali.org/t/fixing-the-issue-of-wifite2-3-0-0-being-unable-to-use-libnexmonkali/16587
(patch by apk0mix5900). The forum tells you to run `wget … | sudo bash`. Instead, this folder has a **reviewed local copy**
(`phone-scripts/wifite-nexmon_nh.sh`, commit `0ec07cb`). It only backs up wifite's `airmon.py`, appends a hook to it and adds
`nexmon_nh.py`. That makes wifite skip the `iw` monitor switch (which fails with -95) and use aireplay instead of scapy for deauth.

**Why it "didn't work" for the S10 user in the thread:** the patch only activates when a library named
`libnexmonkali.so` is loaded. The S10 guide installs it as `/lib/kalilibnexmon.so`, so the patch never switches on.
`phone-scripts/wifite-fix.sh` installs the library under both names and applies the patch:

```bash
# Kali terminal (after installer step 8 has copied the scripts to the phone)
sudo bash /sdcard/nethunter-scripts/wifite-fix.sh
# use:
sh /sdcard/nethunter-scripts/monitor-on.sh             # in AndroidSu terminal first
LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0       # in Kali terminal
```

It also checks that the Wi-Fi driver name is one the patch knows (`bcmsdh_sdmmc`/`dhd`/`brcmfmac`). If not, it prints a one-line fix.
After an `apt upgrade` that updates wifite, run it again (or `apt-mark hold wifite`). If it still fails, the thread's
author asks for the output of `wifite -vv`. A fallback from the thread is to keep the older wifite (2.x) with `apt-mark hold wifite`.

If `nexutil` is missing or airodump shows no packets: check that the Nexmon module is turned on in Magisk,
and that the NetHunter kernel is the one running (`uname -a` should mention NetHunter / v0lk3n).
A good alternative is an external USB Wi-Fi adapter (RTL8812AU / RTL88x2BU / ATH9K_HTC are supported by the kernel) via an OTG adapter.

### Kismet — needs an EXTERNAL adapter (TESTED)

**Kismet does NOT work with the internal Wi-Fi (wlan0 / nexmon).** Verified live on 2026-12-19 — Kismet fails with:
```
wlan0 failed to create monitor vif interface 'wlan0mon' ...
failed to put interface 'wlan0' in monitor mode: ... Invalid argument
```
Kismet drives Wi-Fi through **nl80211/netlink** (it insists on creating a `wlan0mon` vif and setting monitor
mode that way). The nexmon firmware doesn't implement those calls, and the `LD_PRELOAD` shim only covers the
**older ioctl path** that `airodump-ng`/`wifite`/`Hijacker` use — it doesn't help Kismet. No source flags fix this.

- **Internal chip → use `airodump-ng` / `wifite` / Hijacker** (these work via the nexmon shim), not Kismet.
- **Kismet → use an external USB adapter** (RTL8812AU / RTL88x2BU / ATH9K_HTC via OTG). Then it's native:
  ```bash
  sudo bash /sdcard/nethunter-scripts/kismet-start.sh wlan1   # external adapter
  ```
  Web UI: open `http://localhost:2501` in the phone browser, or `adb forward tcp:2501 tcp:2501` and open it on the PC.

Run `sudo bash /sdcard/nethunter-scripts/kismet-start.sh` with no interface and it prints this guidance plus the
Wi-Fi interfaces it currently sees (to help you spot an external adapter).

## 10. Optional: remove the bootloader warning

Reboot to recovery → **Apply update → Apply from ADB**:
```bash
adb -d sideload G97X_Splash_Screen_Changer_by_SoLdieR9312_splash.zip
```
It reboots by itself when done. (Other styles: `_black`, `_clean`, `_soldier` from the same release.)

---

## Fallback: stick exactly to the official guide's versions (LOS 22.2)

If you want the official guide's set exactly (Android 15):

```bash
./download.sh --legacy      # adds ./files/legacy-los22.2/
```
Use `recovery.img`, `vbmeta.img`, `lineage-22.2-…zip` and `MindTheGapps-15.0.0-…zip` from that folder in
steps 5–6. **Then you must NOT use the `los-sixteen` NetHunter image.** Build the installer with `./build.py -k beyond1lte-los -15 -fs full`
(§8), so the kernel is the Android 15 one.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Boots into stock recovery / Lineage recovery is gone | You booted Android right after heimdall. Redo step 5 and go **straight** to recovery. |
| `heimdall` "ERROR: Failed to detect compatible download-mode device" | Try another cable/port, run with `sudo`, or check `lsusb` for `04e8:685d`. |
| `adb sideload` "no devices" | Choose *Apply from ADB* on the phone first. Run `adb kill-server` and try again. |
| Bootloop after the NetHunter module | While it is bootlooping and plugged in, run `adb wait-for-device shell magisk --remove-modules` (removes all Magisk modules and reboots). If adb never connects: in recovery, re-sideload the same LineageOS zip (restores the stock kernel, keeps data) and then Magisk 28.1. Check that the ROM and NetHunter image are the same Android version (§0 #1). |
| Magisk updated to 29 by mistake | Uninstall Magisk via the app (Restore images), then repeat step 7 with 28.1. |
| "OEM unlocking" missing | See step 4.2. It can take 7 days on some firmwares (KG state "Prenormal"). |

## Sources
- Kali S10 guide: https://www.kali.org/docs/nethunter/installing-nethunter-on-the-samsung-galaxy-s10/
- Kali NetHunter images: https://kali.download/nethunter-images/current/
- Device/kernel list (shows that the S10 image = LineageOS 23.2 / "sixteen"): https://gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-kernels/-/blob/main/devices.yml
- S10 kernel + modules (v0lk3n): https://github.com/V0lk3n/nethunter_kernel_samsung_exynos9820/releases
- LineageOS beyond1lte: https://wiki.lineageos.org/devices/beyond1lte/install/ · https://download.lineageos.org/devices/beyond1lte/builds
- Magisk: https://github.com/topjohnwu/Magisk/releases/tag/v28.1
- MindTheGapps 16: https://github.com/MindTheGapps/16.0.0-arm64/releases
