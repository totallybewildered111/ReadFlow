"""Create the next ReadFlow update from two final, signed universal APKs."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import struct
import zipfile


def regions(data):
    with zipfile.ZipFile(io.BytesIO(data)) as apk:
        for entry in apk.infolist():
            if entry.compress_size < 256:
                continue
            name, extra = struct.unpack_from('<HH', data, entry.header_offset + 26)
            start = entry.header_offset + 30 + name + extra
            yield start, start + entry.compress_size


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encode(base, target):
    # Reuse raw compressed entry bodies, leaving headers, alignment and signatures intact.
    offsets = {sha(base[a:b]): a for a, b in regions(base)}
    records, pos = [], 0
    for start, end in sorted(regions(target)):
        match = offsets.get(sha(target[start:end]))
        if match is None:
            continue
        if start > pos:
            records.append(struct.pack('>ii', -1, start - pos) + target[pos:start])
        records.append(struct.pack('>ii', match, end - start))
        pos = end
    if pos < len(target):
        records.append(struct.pack('>ii', -1, len(target) - pos) + target[pos:])
    if len(records) > 50000 or len(target) > 250000000:
        raise ValueError('Update exceeds client limits')
    return struct.pack('>i', len(records)) + b''.join(records)


def restore(base, patch):
    stream = io.BytesIO(patch)
    result = bytearray()
    for _ in range(struct.unpack('>i', stream.read(4))[0]):
        start, n = struct.unpack('>ii', stream.read(8))
        part = stream.read(n) if start == -1 else base[start:start + n]
        if len(part) != n:
            raise ValueError('Incomplete update')
        result.extend(part)
    if stream.read():
        raise ValueError('Trailing data')
    return result


def publish(old, new, base, target, out):
    if not 0 < old < new:
        raise ValueError('Use increasing version codes')
    patch = encode(base, target)
    if len(patch) > 100000000 or restore(base, patch) != target:
        raise ValueError('Reconstruction failed or patch too large')
    out.mkdir(exist_ok=True)
    raw = out / f'{old}-{new}.bin'
    info = out / f'{old}.json'
    latest = out / f'{new}.json'
    if raw.exists() or latest.exists():
        raise FileExistsError('Refusing to replace a published update')
    if info.exists() and json.loads(info.read_text())['to'] != old:
        raise ValueError('This source version already has an update')
    raw.write_bytes(patch)
    latest.write_text(json.dumps({'from': new, 'to': new}) + '\n')
    info.write_text(json.dumps({'from': old, 'to': new, 'bytes': len(patch),
                                'base': sha(base), 'sha256': sha(target)}) + '\n')
    print(f'{len(target):,} bytes -> {len(patch):,} bytes to download')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('old_code', type=int)
    parser.add_argument('new_code', type=int)
    parser.add_argument('base', type=Path)
    parser.add_argument('target', type=Path)
    args = parser.parse_args()
    publish(args.old_code, args.new_code, args.base.read_bytes(), args.target.read_bytes(),
            Path(__file__).resolve().parents[1] / 'updates')
