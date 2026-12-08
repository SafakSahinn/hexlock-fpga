#!/usr/bin/env bash
# RTL-to-GDS flow for both configurations with OpenLane 1 (Docker) and the SKY130A PDK.
# Usage (inside WSL, from the repository root): bash asic/run_openlane.sh
# Expects OpenLane in ~/OpenLane and the PDK in ~/.ciel (OpenLane's defaults).
set -euo pipefail
REPO=$(pwd)
OL=${OPENLANE_DIR:-$HOME/OpenLane}
for H in 0 1; do
  d=$OL/designs/hexlock_h$H
  rm -rf "$d"
  mkdir -p "$d/src"
  cp "$REPO"/rtl/*.v "$d/src/"
  sed "s/@H@/$H/" "$REPO/asic/config.json" > "$d/config.json"
done
cd "$OL"
make quick_run QUICK_RUN_DESIGN=hexlock_h0 > /tmp/ol_h0.log 2>&1 &
make quick_run QUICK_RUN_DESIGN=hexlock_h1 > /tmp/ol_h1.log 2>&1
wait
tail -n 3 /tmp/ol_h0.log /tmp/ol_h1.log
