#!/bin/bash
# nexmon_nh installer script
# temporary patch until merged upstream

set -e

TOOLS_DIR="/usr/lib/python3/dist-packages/wifite/tools"
PATCH_FILE="$TOOLS_DIR/nexmon_nh.py"
AIRMON_FILE="$TOOLS_DIR/airmon.py"
AIRMON_BACKUP="$TOOLS_DIR/airmon.py.nexmon_nh.bak"

# check wifite installed
if ! which wifite >/dev/null 2>&1; then
    echo "[!] wifite not installed, please run: apt install wifite"
    exit 1
fi

# check tools dir exist
if [ ! -d "$TOOLS_DIR" ]; then
    echo "[!] wifite tools dir not found: $TOOLS_DIR"
    exit 1
fi

# check airmon.py exist
if [ ! -f "$AIRMON_FILE" ]; then
    echo "[!] airmon.py not found: $AIRMON_FILE"
    exit 1
fi

echo "[+] wifite found installing nexmon_nh patch"

# backup airmon.py before modify
# if backup already exist do not overwrite it
# so rerun script can not replace good backup with patched file
if [ -f "$AIRMON_BACKUP" ]; then
    echo "[+] backup already exist skip: $AIRMON_BACKUP"
else
    cp "$AIRMON_FILE" "$AIRMON_BACKUP"
    echo "[+] backup created: $AIRMON_BACKUP"
fi

# rm the old patch file if exist
rm -f "$PATCH_FILE"

# write patch file
cat > "$PATCH_FILE" <<'PYEOF'
#!/usr/bin/env python
# -*- coding: utf-8 -*-

"""
libnexmonkali compatibility patch of wifite for nexmon kali nethunter phone
makes wifite skip iw monitor switch and use aireplay instead of scapy
only active when libnexmonkali loaded and interface is broadcom
Github@libnexmonkali: https://github.com/pr0misc/Libnexmonkali-Plus
"""

import os
import re

_LIB = 'libnexmonkali.so'
_ESC = re.compile(r'\\040|\\011|\\012|\\134')
_BCM = {'bcmsdh_sdmmc', 'dhd', 'brcmfmac'}


def _on():
    # check libnexmonkali loaded in current process
    try:
        with open('/proc/self/maps') as f:
            for line in f:
                # maxsplit 5 so path with spaces stays whole in parts 5
                parts = line.split(maxsplit=5)
                if len(parts) <= 5:
                    continue
                path = _ESC.sub(' ', parts[5].strip())
                path = path.removesuffix(' (deleted)')
                if os.path.basename(path).startswith(_LIB):
                    return True
    except OSError:
        pass
    # fallback check LD_PRELOAD
    return _LIB in os.environ.get('LD_PRELOAD', '')


def _target(interface):
    # check interface driver is broadcom
    try:
        link = f'/sys/class/net/{interface}/device/driver'
        driver_path = os.readlink(link)
        driver_name = os.path.basename(driver_path)
        return driver_name in _BCM
    except OSError:
        return False


def apply_patches():
    # main patch entry returns true if applied
    if not _on():
        return False

    try:
        from .airmon import Airmon
        from .iw import Iw

        # airmon start and do nothing
        # libnexmonkali can not switch monitor via iw so just return name
        def start(cls, interface, *args, **kwargs):
            name = getattr(interface, 'interface', interface)
            Airmon.base_interface = name
            cls.use_ipiw = True
            return name

        Airmon.start = classmethod(start)

        # skip iw dev set type monitor which fails with -95
        original_is_monitor = Iw.__dict__['is_monitor']
        if isinstance(original_is_monitor, (classmethod, staticmethod)):
            original_is_monitor = original_is_monitor.__func__

        def is_monitor(interface, *args, **kwargs):
            if _on() and _target(interface):
                return True
            return original_is_monitor(interface, *args, **kwargs)

        Iw.is_monitor = staticmethod(is_monitor)

        # disable scapy deauth
        # libnexmonkali can not make scapy work
        # back to the aireplay
        from wifite.native import deauth as native_deauth

        native_deauth.ScapyDeauth.is_available = classmethod(lambda cls: False)
        native_deauth.is_available = lambda: False

        # clear cached availability flags
        # if wifite already cached true before patch runs
        # overwrite cache to false
        from wifite.tools.aireplay import Aireplay

        Aireplay._native_deauth_available = False

        try:
            from wifite.tools.aireplay import ContinuousDeauth

            ContinuousDeauth._native_available = False
        except ImportError:
            pass

        return True

    except Exception:
        return False
PYEOF

echo "[+] written: $PATCH_FILE"

# check if hook already in airmon.py if not append
if grep -q "nexmon_nh" "$AIRMON_FILE"; then
    echo "[+] hook already in airmon.py skip"
else
    cat >> "$AIRMON_FILE" <<'PYEOF'


# add nexmon_nh
# to fix the libnexmonkali of the nexmon kali nethunter phone
try:
    from .nexmon_nh import apply_patches as _nh_apply
    _nh_apply()
except Exception:
    pass
PYEOF
    echo "[+] hook appended to: $AIRMON_FILE"
fi

# syntax check both file
# python is very sensitive to indentation so check now
python3 -m py_compile "$PATCH_FILE" && echo "[+] nexmon_nh.py syntax ok"
python3 -m py_compile "$AIRMON_FILE" && echo "[+] airmon.py syntax ok"

echo "[+] done"
echo "[+] verify with: LD_PRELOAD=/lib/libnexmonkali.so wifite -i wlan0"