#!/usr/bin/env python3
"""Collect every line the game says aloud, split templates into pieces, and write the list
of clips to record. The same normalising rules live in godot/scripts/audio/voice.gd.

usage: voice_lines.py <godot dir> <services.json or ''> <out lines.json>
"""
import hashlib, json, os, re, sys

GD, SERVICES, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
CJK = re.compile(r"[一-鿿]")
NUM = "零一二三四五六七八九"

def zh_num(n):
    n = int(n)
    if n < 10:
        return NUM[n]
    if n < 20:
        return "十" + (NUM[n % 10] if n % 10 else "")
    if n < 100:
        return NUM[n // 10] + "十" + (NUM[n % 10] if n % 10 else "")
    if n < 1000:
        r = NUM[n // 100] + "百"
        m = n % 100
        if m == 0:
            return r
        if m < 10:
            return r + "零" + NUM[m]
        return r + (NUM[m // 10] + "十") + (NUM[m % 10] if m % 10 else "")
    return "".join(NUM[int(c)] for c in str(n))

ENGLISH = re.compile(r"[A-Za-z][A-Za-z ,.'’!?-]{6,}")
PCT = re.compile(r"(?<![A-Za-z0-9-])(\d+)\s*%")
INT = re.compile(r"(?<![A-Za-z0-9-])(\d+)(?![A-Za-z0-9-])")
PUNCT = re.compile(r"[，。、！？：；．,.!?:;（）()「」『』《》〈〉　…—・\t\n]+")

def norm(t):
    """Text as it is spoken: English phrases dropped, numbers read out, pauses marked with |."""
    t = t.replace("臺", "台")
    t = ENGLISH.sub("", t)
    t = t.replace(" ", "")
    t = PCT.sub(lambda m: "百分之" + zh_num(m.group(1)), t)
    t = INT.sub(lambda m: zh_num(m.group(1)), t)
    t = PUNCT.sub("|", t)
    return "|".join(p for p in t.split("|") if p.strip())

def key_of(t):
    return norm(t).replace("|", "")

def literals(src):
    return re.findall(r'"((?:[^"\\]|\\.)*)"', src)

items = {}   # (set, key) -> text to record

def add(vset, text):
    k = key_of(text)
    if len(CJK.findall(k)) == 0 or len(k) > 160:
        return
    if (vset, k) not in items:
        spoken = norm(text).replace("|", "，")
        items[(vset, k)] = spoken + ("。" if not spoken.endswith("。") else "")

def add_template(vset, lit):
    lit = lit.replace("\\n", "，")
    if "%" not in lit.replace("%%", ""):
        add(vset, lit.replace("%%", "%"))
    pieces = re.split(r"%[-0-9.]*[sdf]", lit.replace("%%", "%"))
    for p in pieces:
        for unit in norm(p).split("|"):
            if unit:
                add(vset, unit)

def scan(path, vset, only_calls=False):
    src = open(path, encoding="utf-8").read()
    if only_calls:
        chunks = re.findall(r"(?:say|_say|_speak|speak)\((.*)", src)
        src = "\n".join(chunks)
    for lit in literals(src):
        if len(CJK.findall(lit)) >= 1:
            add_template(vset, lit)

S = os.path.join(GD, "scripts")
scan(os.path.join(S, "war", "campaign.gd"), "tw")
scan(os.path.join(S, "war", "oob.gd"), "tw")
scan(os.path.join(S, "main.gd"), "tw", only_calls=True)
scan(os.path.join(S, "transit", "rail.gd"), "ann", only_calls=True)
scan(os.path.join(S, "transit", "metro.gd"), "ann", only_calls=True)
# station names of the harbour line
for lit in literals(open(os.path.join(S, "transit", "metro.gd"), encoding="utf-8").read()):
    if 2 <= len(lit) <= 8 and CJK.search(lit) and lit == key_of(lit):
        add("ann", lit)
# real lines: every stop and line name
if SERVICES and os.path.exists(SERVICES):
    for sv in json.load(open(SERVICES, encoding="utf-8"))["services"]:
        add("ann", sv["name"])
        for st in sv["stops"]:
            add("ann", st["name"])
# numbers read out in templates
for vset in ("tw", "ann"):
    for n in range(0, 101):
        add(vset, zh_num(n))
    add(vset, "百分之")

out = [{"set": s, "key": k, "text": t, "file": hashlib.sha1(k.encode("utf-8")).hexdigest()[:16]} for (s, k), t in sorted(items.items())]
json.dump(out, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print("clips", len(out), {s: sum(1 for o in out if o["set"] == s) for s in ("tw", "ann")})
