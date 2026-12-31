#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Kill AirDrop Processes
# @raycast.mode silent
# @raycast.packageName System

# Optional parameters:
# @raycast.icon 🔫

# @Documentation:
# @raycast.description Force kill all AirDrop processes
# @raycast.author Linus Salzmann
# @raycast.authorURL https://github.com/linus569

if killall -9 'AirDrop' 2>/dev/null; then
  echo "Killed AirDrop processes"
else
  echo "No AirDrop processes running"
fi
