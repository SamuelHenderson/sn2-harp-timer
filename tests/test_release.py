import hashlib
import io
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import build_release as release

class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / "repo"
        self.root.mkdir()
        for rel in release.FILES:
            dst = self.root / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(release.ROOT / rel, dst)
        self.output = Path(self.temp.name) / "output"

    def test_version_matches_runtime_source(self):
        self.assertRegex(release.version(self.root), r"^\d+\.\d+\.\d+(?:-(?:rc|dev)\.\d+)?$")

    def test_malformed_version_rejected(self):
        (self.root / release.VERSION_FILE).write_text('return "../bad"', encoding="utf-8")
        with self.assertRaises(ValueError):
            release.build(self.root, self.output)
        self.assertFalse(self.output.exists())

    def test_exact_archive_contents_and_integrity(self):
        for extra in ("mods/HarpTimer/enabled.txt", "mods/HarpTimer/UE4SS.log",
                      "mods/HarpTimer/Scripts/experimental.lua", "savegame_0.sav"):
            (self.root / extra).write_text("excluded", encoding="utf-8")
        data = release.archive_bytes(self.root)
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            self.assertIsNone(z.testzip())
            self.assertEqual(set(z.namelist()), set(release.FILES.values()))
            for rel, archive_path in release.FILES.items():
                self.assertEqual(z.read(archive_path), (self.root / rel).read_bytes())

    def test_reproducible_bytes(self):
        self.assertEqual(release.archive_bytes(self.root), release.archive_bytes(self.root))

    def test_missing_required_file_rejected(self):
        (self.root / "LICENSE").unlink()
        with self.assertRaises(ValueError):
            release.build(self.root, self.output)
        self.assertEqual(list(self.output.iterdir()), [])

    def test_checksum_and_no_overwrite(self):
        target, checksum, digest = release.build(self.root, self.output)
        self.assertEqual(hashlib.sha256(target.read_bytes()).hexdigest(), digest)
        self.assertEqual(checksum.read_text().strip(), f"{digest}  {target.name}")
        before = target.read_bytes()
        with self.assertRaises(FileExistsError):
            release.build(self.root, self.output)
        self.assertEqual(target.read_bytes(), before)

if __name__ == "__main__":
    unittest.main()
