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
# It also keeps the DHCP reservations in place. The firmware loses most
# Dhcpd_Entry* nodes on commit, and its vendor-class pools hand cameras a
# dynamic address even when one is reserved. So write udhcpd's files directly.
#
# r0_vendor.py fills in the @...@ placeholders below. Do not name them in
# comments: DHCP_LEASES expands to several lines ("static_lease MAC IP" each).
export PATH=/userfs/bin:/usr/bin:/bin:/usr/sbin:/sbin
PPP_IF=@PPP_IF@
VOICE_IF=@VOICE_IF@
PPP_MAC=@PPP_MAC@
VOICE_MAC=@VOICE_MAC@
INTERVAL=10
LEASES='@DHCP_LEASES@'
CONF=/etc/udhcpd.conf
# One letter per try. Each try restarts the Wi-Fi, so never loop forever.
# This box's sh has no $((arithmetic)).
DHCP_TRIES=xxxxx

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

dhcp_ok() {
  [ -z "$LEASES" ] && return 0
  [ -f "$CONF" ] || return 1
  grep -q '^enable Yes' /etc/udhcpd_*option.conf && return 1
  [ "$(grep '^static_lease' "$CONF")" = "$LEASES" ]
}

apply_dhcp() {
  echo "$(date) restoring DHCP reservations"
  ap=$(tcapi get WLan_Common APOn)
  # Wi-Fi off first, so clients come back asking for an address.
  if [ "$ap" = 1 ]; then
    tcapi set WLan_Common APOn 0
    tcapi commit WLan
  fi
  killall -9 udhcpd 2>/dev/null
  sleep 1
  new=$(grep -v '^static_lease' "$CONF")
  {
    echo "$new"
    echo "$LEASES"
  } >"$CONF"
  for f in /etc/udhcpd_*option.conf; do
    new=$(sed 's/^enable .*/enable No/' "$f")
    echo "$new" >"$f"
  done
  : >/etc/udhcpd.leases
  /usr/sbin/udhcpd >/dev/null 2>&1 </dev/null &
  if [ "$ap" = 1 ]; then
    sleep 20
    tcapi set WLan_Common APOn 1
    tcapi commit WLan
  fi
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
  # Internet first, then DHCP.
  if [ -n "$DHCP_TRIES" ] && pidof pppd >/dev/null && ! dhcp_ok; then
    DHCP_TRIES=${DHCP_TRIES#x}
    apply_dhcp
  fi
  sleep "$INTERVAL"
done
