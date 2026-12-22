#!/usr/bin/env python3
"""Read R0's live optical DDM via the vendor PON PHY (SFF-8472).

The unlocked EcoNet image caches a stale RxPower in the EPON_PON tcapi node
(879 on 2026-12-22, does not track the live value). The live source is
/proc/pon_phy/DDMI_check_8472, refreshed by writing to it. Values are raw
16-bit SFF-8472 internal-calibration fields:

  Temperature      1/256 degC   (signed)
  Supply Voltage   100 uV
  Tx Bias Current  2 uA
  Tx / Rx Power    0.1 uW

Usage: r0_optical_power.py <smb-user> <smb-password> [--host HOST]
"""

import argparse
import math
import re
import sys

sys.path.insert(0, "/Users/div/Projects/Cfgs/infra-nixCfg/hosts/vendor/R0")
import r0_vendor

BODY = """
export PATH=/userfs/bin:$PATH
echo 1 > /proc/pon_phy/DDMI_check_8472 2>/dev/null
cat /proc/pon_phy/DDMI_check_8472
"""


def dbm(raw_tenth_microwatt: int) -> float:
    return 10.0 * math.log10(raw_tenth_microwatt * 0.1e-6 / 1e-3)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("user")
    p.add_argument("password")
    p.add_argument("--host", default="192.168.1.1")
    a = p.parse_args()

    conn = argparse.Namespace(host=a.host, share="Samba_Share",
                              user=a.user, password=a.password)
    out = r0_vendor.run_root(conn, BODY, timeout=60.0)

    vals = dict(re.findall(r"^(Supply Voltage|Tx Bias Current|Temperature|Tx power|Rx Power)\s*=\s*(\d+)", out, re.M))
    if len(vals) != 5:
        sys.exit(f"unexpected DDMI output:\n{out}")

    temp = int(vals["Temperature"])
    if temp >= 0x8000:  # signed 16-bit
        temp -= 0x10000

    rx_raw = int(vals["Rx Power"])
    tx_raw = int(vals["Tx power"])
    print(f"Rx Power:        {dbm(rx_raw):6.1f} dBm  (raw {rx_raw})")
    print(f"Tx Power:        {dbm(tx_raw):6.1f} dBm  (raw {tx_raw})")
    print(f"Temperature:     {temp / 256.0:6.1f} C")
    print(f"Supply Voltage:  {int(vals['Supply Voltage']) * 100e-6:.3f} V")
    print(f"Tx Bias Current: {int(vals['Tx Bias Current']) * 2e-3:.2f} mA")


if __name__ == "__main__":
    main()
