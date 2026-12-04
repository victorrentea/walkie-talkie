#!/bin/zsh
#
# docs/shoot-overlay-states.sh, with the photographs taken inside the lab guest `wt-lab`
# instead of beside the installed app on the host (2026-12-04, Victor: *"stările
# overlay-ului: în VM"*). The page and the README pictures are then built here, on the host,
# out of the guest's PNGs — that half is Python and opens no window.
#
# What the guest needs for the pictures to match the host's (each one cost a re-shoot):
#   - a display as wide as the Retina's: at the lab's 1024x768 the flashes and the prompt panel are
#     cut to the screen (14 shots narrower) → `tart set --display 3456x2234`, mode 1728x1117 HiDPI;
#   - the dark appearance: the lab is kept light, and the panel's material follows the system;
#   - the binary where its `assets/` and `helpers/` are found: the repo's layout, under ~/wt-shoot.
# Everything is put back before the shutdown; the display setting after it.
#
# Refuses: a guest somebody else booted (the nightly Wispr labelling run takes it from 22:00),
# battery (Victor: the VM only on AC). Big files go over scp — `tart exec … cat` of a few MB
# dies with "Transport became inactive".
set -euo pipefail
cd "$(dirname "$0")/.."
export TART_HOME="${TART_HOME:-$HOME/tart}"
VM=wt-lab
SSHO=(-o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
state() { tart list --format json | python3 -c "import json,sys;print([v['State'] for v in json.load(sys.stdin) if v['Name']=='$VM'][0])"; }
[ "$(state)" = running ] && { echo "$VM is already running — not this script's to take; wait for it to stop" >&2; exit 1; }
pmset -g batt | head -1 | grep -q "AC Power" || { echo "on battery — the VM runs only on AC" >&2; exit 1; }

swift build
work="$(mktemp -d)"
down() {
  [ "$(state)" = running ] || return 0
  ssh $SSHO "admin@$(tart ip $VM)" 'sudo -n shutdown -h now' >/dev/null 2>&1 || true
  for _ in $(seq 1 200); do [ "$(state)" = running ] || return 0; sleep 1; done
  tart stop $VM
}
trap 'down; tart set $VM --display 1024x768; rm -rf "$work"' EXIT

tart set $VM --display 3456x2234
tools/vm-lab.sh up
ip="$(tart ip $VM)"
tar -cf "$work/payload.tar" .build/out/Products/Debug/WalkieTalkie assets helpers
tart exec $VM mkdir -p /Users/admin/wt-shoot
scp -q $SSHO "$work/payload.tar" teaser/film/dispmode.swift "admin@${ip}:wt-shoot/"
tart exec $VM bash -lc 'set -e; cd ~/wt-shoot && tar -xf payload.tar && ln -sfn out/Products/Debug .build/debug
  swiftc -O dispmode.swift -o dispmode
  ./dispmode 1728 1117 1; sleep 3
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to true"; sleep 3
  RELAY_SHOOT="$PWD/states" WT_PM_SCALE=1 ./.build/debug/WalkieTalkie > shoot.log 2>&1 || { tail -20 shoot.log; exit 1; }
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to false"
  tar -cf states.tar states; ls states | wc -l'
scp -q $SSHO "admin@${ip}:wt-shoot/states.tar" "$work/states.tar"
tart exec $VM rm -rf /Users/admin/wt-shoot
tar -C "$work" -xf "$work/states.tar"
[ -f "$work/states/states.json" ] || { echo "no states.json came back" >&2; exit 1; }
rm -rf docs/states
mv "$work/states" docs/states
python3 docs/build-overlay-states.py
python3 docs/build-readme-shots.py
