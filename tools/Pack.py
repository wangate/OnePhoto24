"""Build the bilingual offline ZIP from the files listed in SHA256SUMS.txt."""
from hashlib import sha256
from pathlib import Path
import re
from zipfile import ZIP_STORED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
NAME = "OnePhoto24-4K.zip"


def manifest():
    items = {}
    for line in (ROOT / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines():
        digest, path = line.split("  ", 1)
        if not re.fullmatch(r"wallpapers/(huaxia|world)/[a-z-]+\.heic", path):
            raise ValueError(path)
        if not re.fullmatch(r"[0-9a-f]{64}", digest) or path in items:
            raise ValueError(line)
        items[path] = digest
    if not items or len({Path(p).name for p in items}) != len(items):
        raise ValueError("Missing or duplicate release assets")
    return items


def offline_gallery():
    page = (ROOT / "index.html").read_text(encoding="utf-8")
    if "const offline = false;" not in page:
        raise ValueError("Missing offline toggle")
    page = page.replace("const offline = false;", "const offline = true;", 1)
    for group in ("huaxia", "world"):
        asset = "previews/" + group + ".js"
        script = (ROOT / asset).read_text(encoding="utf-8")
        pattern = r'<script src="' + re.escape(asset) + r'(?:\?[^"]+)?"></script>'
        page, count = re.subn(pattern, lambda _: "<script>\n" + script + "</script>", page)
        if count != 1:
            raise ValueError(asset)
    return page.encode("utf-8")


def build():
    items = manifest()
    tmp = ROOT / (NAME + ".tmp")
    with ZipFile(tmp, "w") as package:
        def add(path, data):
            # Fixed timestamps and storage make local and hosted builds identical.
            entry = ZipInfo("OnePhoto24/" + path, (2026, 12, 13, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            package.writestr(entry, data, compress_type=ZIP_STORED)
        add("START-HERE.txt", (ROOT / "guides/English.txt").read_bytes())
        add("使用说明.txt", (ROOT / "guides/Chinese.txt").read_bytes())
        add("index.html", offline_gallery())
        for path in ("CREDITS.md", "tools/Verify.swift", "SHA256SUMS.txt"):
            add(path, (ROOT / path).read_bytes())
        for path, digest in items.items():
            data = (ROOT / path).read_bytes()
            if sha256(data).hexdigest() != digest:
                raise ValueError("Checksum mismatch for " + path)
            add(path, data)
    with ZipFile(tmp) as package:
        if package.testzip() is not None or len(package.infolist()) != len(items) + 6:
            raise ValueError("Invalid offline package")
    tmp.replace(ROOT / NAME)
    print(f"Verified {len(items)} HEIC files. Built {NAME}.")


if __name__ == "__main__":
    build()
