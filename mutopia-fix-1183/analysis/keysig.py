# Print the key signature events of each MIDI file in a zip.
import sys, zipfile, struct
z = zipfile.ZipFile(sys.argv[1])
for n in sorted(z.namelist()):
    d = z.read(n); i = 0; found = []
    while True:
        i = d.find(b"\xff\x59\x02", i)
        if i < 0: break
        sf = struct.unpack("b", d[i+3:i+4])[0]; mi = d[i+4]
        found.append((sf, mi)); i += 5
    bad = [f for f in found if abs(f[0]) > 7]
    print(n, len(found), "bad:", bad[:3])
