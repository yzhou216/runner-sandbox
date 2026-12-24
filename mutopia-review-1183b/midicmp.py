# Usage: midicmp.py MIDI.tsv PUBLISHED_MIDS.zip PIECE
# Compares the notes (pitch, onset, offset in quarter notes) of each MIDI
# file of a state with the published file of the same music.
import csv, sys, io, zipfile, collections, re
from fractions import Fraction
import mido
tsv, pub, piece = sys.argv[1:4]
def notes_of_mid(data):
    mf = mido.MidiFile(file=io.BytesIO(data)); out = collections.Counter(); keys = collections.Counter()
    for tr in mf.tracks:
        t = 0; on = collections.defaultdict(list)
        for m in tr:
            t += m.time
            if m.type == "note_on" and m.velocity > 0: on[(m.channel, m.note)].append(t)
            elif m.type in ("note_off", "note_on"):
                q = on.get((m.channel, m.note))
                if q: s = q.pop(0); out[(m.note, Fraction(s, mf.ticks_per_beat))] += 1
            elif m.type == "key_signature": keys[m.key] += 1
    return out, keys
new = collections.defaultdict(collections.Counter)
for r in csv.DictReader(open(tsv), delimiter="\t"):
    if r["tpq"] == "ERROR": continue
    tpq = int(r["tpq"])
    new[r["key"].split("/")[-1]][(int(r["note"]), Fraction(int(r["on"]), tpq))] += 1
z = zipfile.ZipFile(pub); pubnames = [n for n in z.namelist() if n.endswith(".mid")]
def pubname(n):
    if piece == "k130": return re.sub(r"^k130(-\d)?\.mid$", r"k130-score\1.mid", n)
    if piece == "hallelujah": return "combined-score.mid" if n == "hallelujah.mid" else n
    if piece == "vivaldi-o3":
        m = re.fullmatch(r"concerto-(\d)(?:-([A-Za-z]+))?(-\d)?\.mid", n)
        return f"{m.group(1)}/{m.group(2) or 'score'}{m.group(3) or ''}.mid"
    return n
same = 0; matched = set()
for n in sorted(new):
    p = pubname(n)
    if p not in pubnames: print("no published file for", n, "->", p); continue
    matched.add(p); old, _ = notes_of_mid(z.read(p))
    if old == new[n]: same += 1
    else:
        a = new[n] - old; b = old - new[n]
        print(f"{n} vs {p}: {sum(new[n].values())} vs {sum(old.values())} notes; only new {sum(a.values())}, only published {sum(b.values())}; e.g. new {sorted(a)[:3]} pub {sorted(b)[:3]}")
print(f"{piece}: {same} of {len(new)} files have the published notes; published files without a match: {sorted(set(pubnames) - matched)}")
