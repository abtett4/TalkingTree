#!/bin/bash
# Starts the Talking Tree patch headless. Run by talkingtree.service at boot; also fine by hand.
# Add --gui to open the patch window with the same audio setup (stop the background copy first:
# sudo systemctl stop talkingtree). Never touches the network. Waits briefly for the USB sound card and the Arduino, then starts
# anyway: the patch keeps retrying the Arduino on its own, so it can be plugged in later.
cd "$(dirname "$0")"

gui=-nogui
rt=-rt
card_wait=20
port_wait=10
if [ "$1" = "--gui" ]; then
  gui=""
  rt=""
  card_wait=1
  port_wait=1
  if systemctl is-active --quiet talkingtree 2>/dev/null; then
    echo "The background copy is running and holds the sound card. Stop it first: sudo systemctl stop talkingtree"
    exit 1
  fi
fi

# Sound card: the first USB audio device, else the Pi's headphone jack.
card=""
for _ in $(seq $card_wait); do
  card=$(awk -F'[][]' '/USB-Audio/ {gsub(/ /, "", $2); print $2; exit}' /proc/asound/cards)
  [ -n "$card" ] && break
  sleep 1
done
[ -z "$card" ] && card=Headphones
dev="plughw:CARD=$card,DEV=0"

# Find that device's number in Pd's list (Pd numbers devices from 1 on the command line).
idx=$(pd -nogui -noprefs -noaudio -alsa -alsaadd "$dev" -listdev -send "pd quit" 2>&1 |
  awk -v d="$dev" '/audio output devices/ {out=1} out && index($0, d) {print $1 + 1; exit}')
idx=${idx:-1}

# Arduino: Unos show up as ttyACM*, most clones as ttyUSB*.
port=""
for _ in $(seq $port_wait); do
  port=$(ls /dev/ttyACM* /dev/ttyUSB* 2>/dev/null | head -n 1)
  [ -n "$port" ] && break
  sleep 1
done
port=${port:-/dev/ttyACM0}

echo "talkingtree: audio $dev (device $idx), Arduino $port"
exec pd $gui -noprefs $rt -alsa -alsaadd "$dev" -audiooutdev "$idx" -noadc -outchannels 2 \
  -r 44100 -audiobuf 80 -nomidi -send "tt_port symbol $port" talkingtree.pd
