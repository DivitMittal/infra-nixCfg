#!/bin/sh
# R0 WAN MAC hook, installed to /tmp by `nix run .#r0-vendor -- hook`.
#
# Excitel's BNG binds the PPPoE account to the MAC that the stock
# T2122-V1.32EXU build dials from: base MAC + 2 (its libwan_svc.so has an
# incrementMacAddressByTwo patch). The unlocked image (generic V1.30) gives
# nas0_0 a different MAC instead, so CHAP fails. Every WAN rebuild (boot,
# `tcapi commit Wan_PVC0`, web UI save) resets the MAC, so this loop
# watches nas0_0 and puts it back, then redials.
#
# The rootfs is read-only squashfs and /tmp is ramfs, so this does not
# survive a reboot. Re-run the hook after one.
#
# Placeholders filled in by r0_vendor.py: @PPP_IF@ @VOICE_IF@ @PPP_MAC@ @VOICE_MAC@
export PATH=/userfs/bin:/usr/bin:/bin:/usr/sbin:/sbin
PPP_IF=@PPP_IF@
VOICE_IF=@VOICE_IF@
PPP_MAC=@PPP_MAC@
VOICE_MAC=@VOICE_MAC@
INTERVAL=10

mac_of() {
  ifconfig "$1" 2>/dev/null | sed -n 's/.*HWaddr \([0-9A-Fa-f:]*\).*/\1/p'
}

set_mac() {
  ifconfig "$1" down
  ifconfig "$1" hw ether "$2"
  ifconfig "$1" up
}

dial() {
  user=$(tcapi get Wan_PVC0_Entry0 USERNAME)
  pass=$(tcapi get Wan_PVC0_Entry0 PASSWORD)
  srv=$(tcapi get Wan_PVC0_Entry0 SRVNAME)
  mtu=$(tcapi get Wan_PVC0_Entry0 MTU)
  # Same arguments the vendor wan service uses.
  /usr/bin/pppd unit 0 user "$user" password "$pass" nodetach holdoff 4 \
    maxfail 0 usepeerdns lcp-echo-interval 10 lcp-echo-failure 6 \
    plugin pppoe "$PPP_IF" pppoe_srv_name "$srv" noipdefault persist \
    mtu "$mtu" mru "$mtu" ipv6 , >/dev/null 2>&1 &
  mkdir -p /var/run/ppp0
  echo $! >/var/run/ppp0/ppp0.pid
}

while :; do
  if [ -n "$(mac_of "$PPP_IF")" ]; then
    # ifconfig prints upper case; the box has no tr.
    up=$(mac_of "$PPP_IF")
    if [ "$up" != "$PPP_MAC" ]; then
      echo "$(date) $PPP_IF was $up, setting $PPP_MAC"
      killall pppd 2>/dev/null
      sleep 2
      # Free the address first: the voice PVC gets base + 2 on this build.
      [ -n "$(mac_of "$VOICE_IF")" ] && set_mac "$VOICE_IF" "$VOICE_MAC"
      set_mac "$PPP_IF" "$PPP_MAC"
      killall pppd 2>/dev/null
      dial
    elif ! pidof pppd >/dev/null; then
      echo "$(date) pppd not running, dialing"
      dial
    fi
  fi
  sleep "$INTERVAL"
done
