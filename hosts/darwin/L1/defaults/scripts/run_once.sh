#!/usr/bin/env bash

## Turn Spotlight Off (in case of utilisation of alternate tools, eg. Raycast)
mdutil -a -i off
mdutil -E

## Nvram settings (now enforced declaratively in services/power-and-drift.nix)
nvram AutoBoot=%00 # Reset nvram or run ( nvram AutoBoot=%03 ) to revert
nvram auto-boot=true
nvram boot-args='-v'

## Unhide
chflags nohidden /Volumes
chflags nohidden ~/Library

## power management (now enforced declaratively in services/power-and-drift.nix)
pmset -a lowpowermode 0 displaysleep 10 lidwake 0 proximitywake 0 sms 0
pmset -b sleep 15 hibernatemode 3                                  # fast safe sleep on battery
pmset -c sleep 30 hibernatemode 0 powernap 0 tcpkeepalive 0 womp 0 # instant wake on AC
