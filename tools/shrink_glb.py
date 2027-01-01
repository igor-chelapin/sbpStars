"""Уменьшает текстуры внутри GLB/VRM (меньше памяти и размера IPA)."""
import io, json, struct, sys
from PIL import Image

src, dst, limit = sys.argv[1], sys.argv[2], int(sys.argv[3])
data = open(src, 'rb').read()
jlen = struct.unpack('<I', data[12:16])[0]
j = json.loads(data[20:20 + jlen])
bin_ = data[20 + jlen + 8:]
views = j['bufferViews']
chunks = [bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']] for v in views]
for img in j.get('images', []):
    if 'bufferView' not in img:
        continue
    i = img['bufferView']
    im = Image.open(io.BytesIO(chunks[i]))
    if max(im.size) > limit:
        k = limit / max(im.size)
        im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
        out = io.BytesIO()
        im.save(out, 'PNG', optimize=True)
        chunks[i] = out.getvalue()
        img['mimeType'] = 'image/png'
blob = bytearray()
for v, c in zip(views, chunks):
    while len(blob) % 4:
        blob.append(0)
    v['byteOffset'] = len(blob)
    v['byteLength'] = len(c)
    blob += c
while len(blob) % 4:
    blob.append(0)
j['buffers'][0]['byteLength'] = len(blob)
js = json.dumps(j, separators=(',', ':')).encode()
js += b' ' * (-len(js) % 4)
total = 12 + 8 + len(js) + 8 + len(blob)
open(dst, 'wb').write(struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js
                      + struct.pack('<II', len(blob), 0x004E4942) + bytes(blob))
print(dst, len(data) // 1024, '->', total // 1024, 'KB')
