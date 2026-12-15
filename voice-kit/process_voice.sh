#!/usr/bin/env bash
# Turn raw voice recordings into broadcast-style clips for the game.
# Usage: ./process_voice.sh <folder with raw files named like intro_tw.wav / .m4a / .mp3> <output folder>
# Output: <id>.mp3, mono 44.1 kHz, broadcast EQ + compression + loudness normalised.
set -euo pipefail
in="$1"; out="$2"
mkdir -p "$out"
for f in "$in"/*; do
  [ -f "$f" ] || continue
  id="$(basename "${f%.*}")"
  chain="highpass=f=90,lowpass=f=12500,equalizer=f=180:t=q:w=1:g=2,equalizer=f=3200:t=q:w=1.2:g=3.5,acompressor=threshold=-22dB:ratio=4:attack=5:release=120:makeup=3,loudnorm=I=-15:TP=-1.5:LRA=7"
  case "$id" in
    intro_alert|strat_evac) chain="highpass=f=250,lowpass=f=5500,equalizer=f=1800:t=q:w=1:g=5,acompressor=threshold=-24dB:ratio=6:makeup=4,aecho=0.8:0.6:90|160:0.25|0.15,loudnorm=I=-15:TP=-1.5" ;;
    fire_*|act_*|react_*) chain="highpass=f=300,lowpass=f=4200,equalizer=f=1500:t=q:w=1:g=6,acompressor=threshold=-26dB:ratio=8:makeup=6,loudnorm=I=-14:TP=-1.5" ;;
  esac
  ffmpeg -loglevel error -y -i "$f" -ac 1 -ar 44100 -af "silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse,$chain" -b:a 96k "$out/$id.mp3"
  echo "ok $id"
done
