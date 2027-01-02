"""Build an allowlisted HarpTimer distribution, after all tests pass."""
import argparse
import hashlib
import io
from pathlib import Path
import re
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MOD = Path("mods/HarpTimer")
VERSION_FILE = MOD / "Scripts/harp_version.lua"
SCRIPTS = ("main.lua", "harp_version.lua", "harp_config.lua",
           "harp_status.lua", "hud.lua", "hud_layout.lua")
DOCS = ("README.md", "CONFIGURATION.md", "CHANGELOG.md", "LICENSE")
FILES = {
    **{str(MOD / "Scripts" / name): f"HarpTimer/Scripts/{name}" for name in SCRIPTS},
    str(MOD / "config.ini"): "HarpTimer/config.ini",
    **{name: f"HarpTimer/{name}" for name in DOCS},
}
LUA_TESTS = ("test_config.lua", "test_hud.lua", "test_monitor.lua")


def version(root):
    text = (root / VERSION_FILE).read_text(encoding="utf-8")
    match = re.fullmatch(r'(?:--[^\n]*\n)*\s*return\s+"(\d+\.\d+\.\d+(?:-(?:rc|dev)\.\d+)?)"\s*', text)
    if not match:
        raise ValueError("Invalid version metadata")
    return match.group(1)


def archive_bytes(root):
    # Only explicitly enumerated files. No recursive discovery or game data.
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for rel, name in sorted(FILES.items(), key=lambda entry: entry[1]):
            source = root / rel
            if not source.is_file() or source.is_symlink():
                raise ValueError(f"Required regular file missing: {rel}")
            # Stable metadata for reproducible archives with identical source bytes.
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            z.writestr(info, source.read_bytes(), compress_type=zipfile.ZIP_DEFLATED,
                       compresslevel=9)
    result = buf.getvalue()
    with zipfile.ZipFile(io.BytesIO(result)) as z:
        if z.testzip() is not None or set(z.namelist()) != set(FILES.values()):
            raise ValueError("Archive verification failed")
    return result


def build(root, output_dir):
    ver = version(root)
    name = f"SN2-Harp-Timer-v{ver}.zip"
    output_dir.mkdir(parents=True, exist_ok=True)
    target = output_dir / name
    checksum = output_dir / (name + ".sha256")
    if target.exists() or checksum.exists():
        raise FileExistsError(f"Release output already exists: {target} or checksum")
    data = archive_bytes(root)
    digest = hashlib.sha256(data).hexdigest()
    created = []
    try:
        with target.open("xb") as f:
            created.append(target)
            f.write(data)
        with checksum.open("x", encoding="ascii", newline="\n") as f:
            created.append(checksum)
            f.write(f"{digest}  {name}\n")
        if hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise ValueError("Written archive checksum verification failed")
    except BaseException:
        for path in reversed(created):
            path.unlink(missing_ok=True)
        raise
    return target, checksum, digest


def run_tests(root, lua):
    for filename in LUA_TESTS:
        subprocess.run([lua, str(Path("tests") / filename)], cwd=root, check=True)
    subprocess.run([sys.executable, "-B", "-m", "unittest", "discover", "-s", "tests",
                    "-p", "test_release.py"], cwd=root, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", default="lua", help="Lua executable (5.4 recommended)")
    parser.add_argument("--output-dir", type=Path, default=ROOT.parent / "Releases",
                        help="Destination; defaults to a Releases folder beside the repository")
    args = parser.parse_args()
    try:
        run_tests(ROOT, args.lua)
        target, checksum, digest = build(ROOT, args.output_dir.resolve())
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print(f"Build refused: {exc}", file=sys.stderr)
        return 1
    print(f"Created {target}\nChecksum {checksum}\nSHA256 {digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
