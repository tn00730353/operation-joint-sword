#!/usr/bin/env python3
"""Record one share of the game's lines with BreezyVoice (Taiwan Mandarin), on the CPU.
Run from inside a BreezyVoice checkout.

usage: voice_gen.py <lines.json> <shard> <shards> <out dir>
"""
import json, os, subprocess, sys, time
import torch
import soundfile as sf
import torchaudio
# torchaudio's sox backend crashes (segfault) reading the prompt on the runners: read and write wav
# with soundfile instead, everywhere BreezyVoice calls torchaudio.load / save
def _ta_load(path, *a, **k):
    data, sr = sf.read(str(path), dtype="float32", always_2d=True)
    return torch.from_numpy(data.T.copy()), sr
def _ta_save(path, src, sample_rate, *a, **k):
    sf.write(str(path), src.detach().cpu().float().numpy().T, int(sample_rate))
torchaudio.load = _ta_load
torchaudio.save = _ta_save
from single_inference import single_inference, CustomCosyVoice
from g2pw import G2PWConverter

LINES, SHARD, SHARDS, OUT = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
PROMPT = "data/example.wav"
PROMPT_TEXT = "在密碼學中，加密是將明文資訊改變為難以讀取的密文內容，使之不可讀的方法。只有擁有解密方法的對象，經由解密過程，才能將密文還原為正常可讀的內容。"

items = json.load(open(LINES, encoding="utf-8"))
mine = [o for i, o in enumerate(items) if i % SHARDS == SHARD]
print("shard", SHARD, "of", SHARDS, "clips", len(mine), flush=True)
cosy = CustomCosyVoice("MediaTek-Research/BreezyVoice-300M")
torch.set_num_threads(max(1, os.cpu_count() or 1))
print("model loaded", flush=True)
g2p = G2PWConverter()
print("g2pw loaded", flush=True)
t0 = time.time()
failed = 0
for n, o in enumerate(mine):
    d = os.path.join(OUT, o["set"])
    os.makedirs(d, exist_ok=True)
    ogg = os.path.join(d, o["file"] + ".ogg")
    if os.path.exists(ogg):
        continue
    wav = "/tmp/clip.wav"
    try:
        single_inference(PROMPT, o["text"], wav, cosy, g2p, PROMPT_TEXT)
        # trim the silence at both ends, slightly faster for announcements, mono vorbis
        af = "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05,areverse,silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.08,areverse"
        if o["set"] == "ann":
            af += ",atempo=1.04"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-af", af, "-ac", "1", "-ar", "24000",
                        "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    except Exception as e:
        failed += 1
        print("FAILED", o["key"], e, flush=True)
    if n % 10 == 0 or n < 3:
        el = time.time() - t0
        print("done %d/%d  %.0fs elapsed" % (n + 1, len(mine), el), flush=True)
print("shard finished, failed", failed, "time", round(time.time() - t0), flush=True)
