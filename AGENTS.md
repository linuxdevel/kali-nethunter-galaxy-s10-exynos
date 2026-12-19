# AGENTS.md — ~/src/s10

Guidance for AI agents working in this repo. Humans: see `README.md` instead.

## What this project is

Scripts + docs to install **Kali NetHunter on a Samsung Galaxy S10 `SM-G973F` / `SM-G973F/DS`**
(Exynos 9820, codename **`beyond1lte`**). Not a software project — no build, no tests. The "product"
is a repeatable, well-explained install procedure a non-expert can follow.

It was **installed end-to-end successfully on 2026-12-19**; the scripts reflect what actually worked,
not just the upstream guide's theory.

## Files

| File | Purpose |
|------|---------|
| `download.sh` | Fetches every image/APK/zip into `./files/`, verifies SHA256 where published. `--legacy` also grabs the LOS 22.2 set. |
| `install-phone.sh` | Interactive, step-by-step installer. Drives `adb`/`heimdall`, waits for the phone, tells the user exactly which buttons to hold. `list` / `<n>` / `recover` subcommands. |
| `phone-scripts/` | Pushed to the phone at `/sdcard/nethunter-scripts/`: `monitor-on.sh`, `monitor-off.sh`, `kismet-start.sh`, `wifite-fix.sh`, `wifite-nexmon_nh.sh`, `hijacker-settings.txt`. |
| `README.md` | Human-facing guide. Keep it and `install-phone.sh` in sync. |
| `files/` | Downloaded artifacts (gitignored in spirit — large; don't commit). `files/_work/` holds the pulled magisk_patched image. |
| `nethunter.jpg` | Screenshot the user supplied (Instagram post → mobile-hacker.com blog). Source of the "wifite doesn't work" tip. |

## The working stack (keep these matched!)

- LineageOS **23.2 / Android 16** (`beyond1lte`) + MindTheGapps **16**
- **Magisk 31.1** — **NOT 28.1** (see gotcha below)
- NetHunter `kali-nethunter-2026.3-beyond1lte-los-sixteen-full.zip` as a Magisk module (kernel is inside it)
- Optional: magisk-overlayfs, nexmon-s10, PlayIntegrityFix(skipped — stale)

The single most important rule: **the NetHunter image, the LineageOS major version, and the kernel must
all be the same Android generation** ("sixteen" = LOS 23.2 = Android 16). Don't mix "fifteen"/"sixteen".

## Hard-won gotchas (do not regress these)

1. **Magisk 28.1 cannot boot on Android 16.** The Kali guide's "use 28.1, avoid 29+" is only valid for
   LOS 22.2 (Android 15). On 23.2, a 28.1-patched boot drops straight to **Download mode** (looks bricked).
   Root with **current Magisk**, by **patching `boot.img` in the Magisk app** then `heimdall flash --BOOT`.
   Do NOT reintroduce the recovery "sideload Magisk.zip" method.
2. **Recovery is cheap over USB.** Prefer `adb reboot download` / `adb reboot recovery` over button combos.
   Button combos are the fallback when adb is unavailable, and the exact timing matters (see step 1 help text).
3. **Un-bricking:** `heimdall flash --BOOT files/boot.img` restores a clean bootable (unrooted) system,
   keeps data. `./install-phone.sh recover` automates it. Keep `files/boot.img` (clean) and
   `files/_work/magisk_patched.img` (rooted) around as the two recovery images.
4. **Root's mount namespace** sees emulated storage at `/data/media/0`, NOT `/sdcard`. Matters for any
   `su -c "cp ... "` into the chroot (`/data/local/nhsystem/kali-arm64`).
5. **NetHunter "no busybox detected"** on first launch = timing, not a real failure. Force-stop + reopen.
6. **"Signature verification failed"** in recovery sideload is normal — always Yes.
7. **wifite 3.0.0** (the "package that doesn't work" from the blog) needs `phone-scripts/wifite-fix.sh`
   and the nexmon lib loaded as `libnexmonkali.so`: `LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0`.
8. **Only `SM-G973F`/F-DS.** Never apply to Snapdragon S10 (U/W/N) or S10e/S10+ — different codenames.

## Conventions

- Shell: `bash`, keep `bash -n` clean. `install-phone.sh` uses helper fns `phone()/keys()/enter()/sideload()/
  wait_adb()/wait_heimdall()/watch_boot()/recover_clean_boot()`. **Every `enter` prompt must print its
  instructions (and any button combo) BEFORE the prompt** — a user hit the opposite and it caused a misflash.
- When giving button instructions, always say the phone must be OFF first (where relevant), which buttons to
  hold, when to plug the cable, and when to release. Be explicit; the user is not an expert.
- Pin exact versions/URLs in `download.sh` with SHA256 where the source publishes one. LineageOS nightlies
  expire — `LOS_DATE` + the three LOS checksums are expected to need periodic bumping.
- Don't commit anything under `files/` (multi-GB). Don't commit secrets (there are none here).

## When updating

- Change `install-phone.sh` and `README.md` together.
- A newer LineageOS build → update `LOS_DATE`, `boot.img`/`recovery.img`/`vbmeta.img`/ROM SHA256 in
  `download.sh` (from https://download.lineageos.org/devices/beyond1lte/builds).
- If a Magisk version stops booting a new Android build, bump the Magisk APK in `download.sh`; the
  patch-boot flow + `recover` already handle a failed attempt gracefully.
