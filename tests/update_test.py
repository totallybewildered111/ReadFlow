import io
import json
import sys
import tempfile
from pathlib import Path
import unittest
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.make_update import publish, restore, sha


def fixture(text):
    data = io.BytesIO()
    with ZipFile(data, 'w') as z:
        z.writestr('code', text)
        z.writestr('lib', bytes(range(256)) * 1024)
        z.writestr('assets/font', bytes(range(200)) * 100)
        z.writestr('version', text)
    return data.getvalue()


class UpdateTest(unittest.TestCase):
    def test_roundtrip(self):
        base, target = fixture('old'), fixture('new content')
        with tempfile.TemporaryDirectory() as d:
            out = Path(d)
            publish(6, 7, base, target, out)
            patch = (out / '6-7.bin').read_bytes()
            manifest = json.loads((out / '6.json').read_text())
            self.assertLess(len(patch), len(target) // 10)
            self.assertEqual(sha(restore(base, patch)), manifest['sha256'])
            self.assertEqual(manifest['base'], sha(base))
            self.assertEqual(manifest['bytes'], len(patch))
            with self.assertRaises(ValueError):
                restore(base, patch[:-1])
            with self.assertRaises(FileExistsError):
                publish(6, 7, base, target, out)


if __name__ == '__main__':
    unittest.main()
