"""Restore the exact v0.4 fonts for Flutter and the bundled browser preview."""
from pathlib import Path
from hashlib import sha256
from tempfile import NamedTemporaryFile

ROOT = Path(__file__).resolve().parent.parent
FONTS = {
    'ReadFlowSample.otf': 'b85b9c3bbe477c29bfaeab6780dcaf16bc09029083760e0e71cc5692164d9817',
    'ReadFlowSans.otf': '74772290837f057721561508872dd6b8095a10769231c45e948b1ce69621e395',
}


def restore():
    for name, digest in FONTS.items():
        parts = sorted((ROOT / 'fonts').glob(name + '.*.part'))
        data = b''.join(part.read_bytes() for part in parts)
        if sha256(data).hexdigest() != digest:
            raise RuntimeError(f'Font parts missing or damaged: {name}')
        for folder in ('mobile/assets', 'preview/web/assets/assets'):
            target = ROOT / folder / name
            if target.exists():
                if sha256(target.read_bytes()).hexdigest() == digest:
                    continue
                raise RuntimeError(f'Preserving locally modified font: {target}')
            target.parent.mkdir(parents=True, exist_ok=True)
            with NamedTemporaryFile(dir=target.parent, delete=False) as tmp:
                tmp.write(data)
            Path(tmp.name).replace(target)


if __name__ == '__main__':
    restore()
