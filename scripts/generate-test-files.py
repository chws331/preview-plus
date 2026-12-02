#!/usr/bin/env python3
"""Generate comprehensive test files for all extensions supported by Preview Plus."""

from __future__ import annotations

import base64
import bz2
import datetime
import gzip
import io
import json
import lzma
import os
import plistlib
import shutil
import sqlite3
import struct
import subprocess
import tarfile
import tempfile
import uuid
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "TestFiles"


def write_bytes(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def write_text(path: Path, text: str, encoding: str = "utf-8") -> None:
    write_bytes(path, text.encode(encoding))


def make_png(width: int = 64, height: int = 64) -> bytes:
    """Create a minimal valid RGB PNG image using pure Python stdlib."""
    raw = bytearray()
    for y in range(height):
        raw.append(0)  # filter type 0 (None)
        for x in range(width):
            r = int((x / max(1, width - 1)) * 220) + 20
            g = int((y / max(1, height - 1)) * 180) + 40
            b = 200 - int(((x + y) / max(1, width + height - 2)) * 140)
            raw.extend((r & 0xFF, g & 0xFF, b & 0xFF))

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


# ---------------------------------------------------------------------------
# Archive Builders (zero external dependencies beyond macOS built-ins)
# ---------------------------------------------------------------------------


def make_zip_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for name, data in entries:
            zi = zipfile.ZipInfo(name, date_time=(2026, 12, 2, 12, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(zi, data)
    return buf.getvalue()


def make_tar_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.USTAR_FORMAT) as tf:
        for name, data in entries:
            ti = tarfile.TarInfo(name)
            ti.size = len(data)
            ti.mtime = 1796198400
            ti.mode = 0o644
            tf.addfile(ti, io.BytesIO(data))
    return buf.getvalue()


def make_lzip(payload: bytes) -> bytes:
    """Create a valid LZIP v1 stream readable by libarchive."""
    raw_lzma = lzma.compress(
        payload,
        format=lzma.FORMAT_RAW,
        filters=[{"id": lzma.FILTER_LZMA1, "lc": 3, "lp": 0, "pb": 2, "dict_size": 1 << 23}],
    )
    header = b"LZIP" + bytes([1, 23])
    crc = zlib.crc32(payload) & 0xFFFFFFFF
    data_size = len(payload)
    member_size = len(header) + len(raw_lzma) + 20
    trailer = struct.pack("<IQQ", crc, data_size, member_size)
    return header + raw_lzma + trailer


def make_compress_z(payload: bytes) -> bytes:
    return subprocess.run(
        ["/usr/bin/compress", "-c"],
        input=payload,
        stdout=subprocess.PIPE,
        check=True,
    ).stdout


def make_bsdtar_archive(entries: list[tuple[str, bytes]], fmt: str) -> bytes:
    env = {**os.environ, "COPYFILE_DISABLE": "1"}
    with tempfile.TemporaryDirectory() as td:
        stage = Path(td) / "stage"
        stage.mkdir()
        top_names: list[str] = []
        for rel, data in entries:
            target = stage / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            top = Path(rel).parts[0]
            if top not in top_names:
                top_names.append(top)
        out_path = Path(td) / f"archive.{fmt}"
        cmd = [
            "/usr/bin/tar",
            "--no-xattrs",
            "--disable-copyfile",
            "-cf",
            str(out_path),
            "--format",
            fmt,
            "-C",
            str(stage),
            *sorted(top_names),
        ]
        subprocess.run(cmd, env=env, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return out_path.read_bytes()


def make_pkg_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    with tempfile.TemporaryDirectory() as td:
        root_dir = Path(td) / "root"
        for rel, data in entries:
            target = root_dir / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        out_pkg = Path(td) / "sample.pkg"
        subprocess.run(
            [
                "/usr/bin/pkgbuild",
                "--root",
                str(root_dir),
                "--identifier",
                "app.previewplus.sample",
                "--version",
                "1.0.0",
                str(out_pkg),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        return out_pkg.read_bytes()


def make_deb_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    """Build a clean GNU/Debian ar archive without ranlib/BSD symbol tables."""
    control_tar_gz = gzip.compress(
        make_tar_bytes([
            ("./control", b"Package: preview-plus-sample\nVersion: 1.0.0\nArchitecture: all\nDescription: Preview Plus sample DEB\n"),
        ])
    )
    data_tar_gz = gzip.compress(make_tar_bytes(entries))
    members = [
        ("debian-binary", b"2.0\n"),
        ("control.tar.gz", control_tar_gz),
        ("data.tar.gz", data_tar_gz),
    ]
    out = bytearray(b"!<arch>\n")
    for name, data in members:
        hdr = f"{name:<16}{'1796198400':<12}{'0':<6}{'0':<6}{'100644':<8}{len(data):<10}`\n".encode("ascii")
        assert len(hdr) == 60
        out += hdr + data
        if len(data) % 2 == 1:
            out += b"\n"
    return bytes(out)


def make_rar4_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    """Build a valid RAR 4.x stored (0x30) archive readable by libarchive."""
    out = bytearray(b"Rar!\x1a\x07\x00")
    main_body = struct.pack("<BHH", 0x73, 0x0000, 13) + b"\x00" * 6
    main_crc = zlib.crc32(main_body) & 0xFFFF
    out += struct.pack("<H", main_crc) + main_body

    for name, data in entries:
        name_bytes = name.encode("utf-8")
        flags = 0x8000
        head_size = 32 + len(name_bytes)
        file_crc = zlib.crc32(data) & 0xFFFFFFFF
        hdr = (
            struct.pack(
                "<BHHIIBIIBBHI",
                0x74,
                flags,
                head_size,
                len(data),
                len(data),
                3,
                file_crc,
                0x5A210000,
                20,
                0x30,
                len(name_bytes),
                0o100644,
            )
            + name_bytes
        )
        hdr_crc = zlib.crc32(hdr) & 0xFFFF
        out += struct.pack("<H", hdr_crc) + hdr + data

    end_body = struct.pack("<BHH", 0x7B, 0x4000, 7)
    end_crc = zlib.crc32(end_body) & 0xFFFF
    out += struct.pack("<H", end_crc) + end_body
    return bytes(out)


def make_cab_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    """Build a valid MSCF uncompressed Cabinet archive readable by libarchive."""
    all_data = b"".join(data for _, data in entries)
    coff_files = 36 + 8
    cffiles = bytearray()
    uoff = 0
    for name, data in entries:
        nb = name.replace("/", "\\").encode("ascii") + b"\x00"
        cffiles += struct.pack("<IIHHHH", len(data), uoff, 0, 0x5A21, 0x6000, 0x20) + nb
        uoff += len(data)
    coff_cab_start = coff_files + len(cffiles)
    cfdata = struct.pack("<IHH", 0, len(all_data), len(all_data)) + all_data
    cb_cabinet = coff_cab_start + len(cfdata)
    cfheader = struct.pack(
        "<4sIIIIIBBHHHHH",
        b"MSCF",
        0,
        cb_cabinet,
        0,
        coff_files,
        0,
        3,
        1,
        1,
        len(entries),
        0,
        1,
        0,
    )
    cffolder = struct.pack("<IHH", coff_cab_start, 1, 0)
    return cfheader + cffolder + bytes(cffiles) + cfdata


def make_lha_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    """Build a valid LHA level-0 (-lh0-) archive readable by libarchive."""
    out = bytearray()
    for name, data in entries:
        nb = name.encode("ascii")
        crc = 0
        for byte in data:
            crc ^= byte
            for _ in range(8):
                crc = (crc >> 1) ^ 0xA001 if (crc & 1) else (crc >> 1)
        body = (
            struct.pack("<5sIIIBBB", b"-lh0-", len(data), len(data), 0x5A210000, 0x20, 0, len(nb))
            + nb
            + struct.pack("<H", crc)
        )
        h_sum = sum(body) & 0xFF
        h_size = len(body)
        out += struct.pack("<BB", h_size, h_sum) + body + data
    out += b"\x00"
    return bytes(out)


def make_cpio_newc(entries: list[tuple[str, bytes]]) -> bytes:
    out = bytearray()
    ino = 1
    for name, data in entries:
        nb = name.encode("utf-8") + b"\x00"
        hdr = (
            f"070701"
            f"{ino:08x}{0o100644:08x}{0:08x}{0:08x}"
            f"{1:08x}{1796198400:08x}{len(data):08x}"
            f"{0:08x}{0:08x}{0:08x}{0:08x}"
            f"{len(nb):08x}{0:08x}"
        ).encode("ascii")
        out += hdr + nb
        while len(out) % 4 != 0:
            out += b"\x00"
        out += data
        while len(out) % 4 != 0:
            out += b"\x00"
        ino += 1
    trailer = b"TRAILER!!!\x00"
    hdr = (
        f"070701"
        f"{0:08x}{0:08x}{0:08x}{0:08x}"
        f"{1:08x}{0:08x}{0:08x}"
        f"{0:08x}{0:08x}{0:08x}{0:08x}"
        f"{len(trailer):08x}{0:08x}"
    ).encode("ascii")
    out += hdr + trailer
    while len(out) % 4 != 0:
        out += b"\x00"
    return bytes(out)


def make_rpm_header(entries: list[tuple[int, int, bytes, int]]) -> bytes:
    index = bytearray()
    store = bytearray()
    for tag, typ, val_bytes, count in entries:
        if typ == 4:
            while len(store) % 4 != 0:
                store += b"\x00"
        offset = len(store)
        store += val_bytes
        index += struct.pack(">IIII", tag, typ, offset, count)
    return (
        b"\x8e\xad\xe8\x01\x00\x00\x00\x00"
        + struct.pack(">II", len(entries), len(store))
        + bytes(index)
        + bytes(store)
    )


def make_rpm_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    cpio_gz = gzip.compress(make_cpio_newc(entries))
    lead = struct.pack(
        ">4sBBHH66sHH16s",
        b"\xed\xab\xee\xdb",
        3,
        0,
        0,
        1,
        b"preview-plus-sample-1.0.0-1.noarch",
        1,
        5,
        b"",
    )
    sig_hdr = make_rpm_header([(1000, 4, struct.pack(">I", len(cpio_gz)), 1)])
    while len(sig_hdr) % 8 != 0:
        sig_hdr += b"\x00"
    main_hdr = make_rpm_header([
        (1000, 6, b"preview-plus-sample\x00", 1),
        (1001, 6, b"1.0.0\x00", 1),
        (1124, 6, b"cpio\x00", 1),
        (1125, 6, b"gzip\x00", 1),
    ])
    return lead + sig_hdr + main_hdr + cpio_gz


# ---------------------------------------------------------------------------
# 1. Archive & Folder
# ---------------------------------------------------------------------------


def generate_archive_folder(png_bytes: bytes) -> None:
    base = OUT_DIR / "01_ArchiveFolder"
    base.mkdir(parents=True, exist_ok=True)

    # SampleFolder
    folder = base / "SampleFolder"
    write_text(
        folder / "README.md",
        "# Sample Folder\n\nPreview Plus folder hierarchy test.\n",
    )
    write_text(
        folder / "docs" / "guide.txt",
        "Folder preview displays nested files, sizes, and modification dates.\n",
    )
    write_text(
        folder / "src" / "hello.swift",
        "import Foundation\n\nprint(\"Hello from SampleFolder\")\n",
    )
    write_bytes(folder / "assets" / "sample.png", png_bytes)
    write_text(folder / ".hidden-note.txt", "Hidden file revealed when Show Hidden Files is enabled.\n")

    common_entries: list[tuple[str, bytes]] = [
        ("README.md", b"# Archive Sample\n\nGenerated for Preview Plus.\n"),
        ("docs/guide.txt", b"Nested guide text inside archive.\n"),
        ("src/main.swift", b"struct App { static func run() {} }\n"),
    ]

    # ZIP & ZIP-based packages (12)
    write_bytes(base / "sample.zip", make_zip_bytes(common_entries))
    write_bytes(
        base / "sample.ipa",
        make_zip_bytes([
            ("Payload/SampleApp.app/Info.plist", b'<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleName</key><string>SampleApp</string></dict></plist>'),
            ("Payload/SampleApp.app/PkgInfo", b"APPL????"),
            ("iTunesMetadata.plist", b'{"bundleVersion":"1.0"}'),
        ]),
    )
    write_bytes(
        base / "sample.apk",
        make_zip_bytes([
            ("AndroidManifest.xml", b"<manifest package=\"app.previewplus.sample\"/>\n"),
            ("classes.dex", b"dex\n035\x00"),
            ("res/values/strings.xml", b"<resources><string name=\"app_name\">Sample</string></resources>\n"),
        ]),
    )
    write_bytes(
        base / "sample.aab",
        make_zip_bytes([
            ("BundleConfig.pb", b"\x08\x01"),
            ("base/manifest/AndroidManifest.xml", b"<manifest package=\"app.previewplus.aab\"/>\n"),
            ("base/dex/classes.dex", b"dex\n035\x00"),
        ]),
    )
    write_bytes(
        base / "sample.jar",
        make_zip_bytes([
            ("META-INF/MANIFEST.MF", b"Manifest-Version: 1.0\nMain-Class: app.previewplus.Main\n"),
            ("app/previewplus/Main.class", b"\xca\xfe\xba\xbe\x00\x00\x00\x41"),
        ]),
    )
    write_bytes(
        base / "sample.war",
        make_zip_bytes([
            ("WEB-INF/web.xml", b"<web-app><display-name>SampleWAR</display-name></web-app>\n"),
            ("index.html", b"<h1>Sample WAR</h1>\n"),
        ]),
    )
    write_bytes(
        base / "sample.ear",
        make_zip_bytes([
            ("META-INF/application.xml", b"<application><display-name>SampleEAR</display-name></application>\n"),
            ("sample.war", make_zip_bytes([("index.html", b"<h1>Nested WAR</h1>\n")])),
        ]),
    )
    write_bytes(
        base / "sample-1.0.0-py3-none-any.whl",
        make_zip_bytes([
            ("sample_pkg/__init__.py", b'__version__ = "1.0.0"\n'),
            ("sample_pkg-1.0.0.dist-info/METADATA", b"Metadata-Version: 2.1\nName: sample-pkg\nVersion: 1.0.0\n"),
            ("sample_pkg-1.0.0.dist-info/WHEEL", b"Wheel-Version: 1.0\nGenerator: preview-plus\n"),
        ]),
    )
    write_bytes(
        base / "sample.vsix",
        make_zip_bytes([
            ("extension/package.json", b'{"name":"preview-plus-sample","version":"1.0.0"}\n'),
            ("extension/README.md", b"# Sample VS Code Extension\n"),
            ("[Content_Types].xml", b"<Types/>"),
        ]),
    )
    write_bytes(
        base / "sample.xpi",
        make_zip_bytes([
            ("manifest.json", b'{"manifest_version":2,"name":"Sample Firefox Add-on","version":"1.0"}\n'),
            ("background.js", b"browser.runtime.onInstalled.addListener(() => {});\n"),
        ]),
    )
    crx_zip = make_zip_bytes([
        ("manifest.json", b'{"manifest_version":3,"name":"Sample Chrome Extension","version":"1.0"}\n'),
        ("service-worker.js", b"chrome.runtime.onInstalled.addListener(() => {});\n"),
        ("popup.html", b"<!doctype html><h1>CRX3 Popup</h1>\n"),
    ])
    write_bytes(base / "sample.crx", b"Cr24" + struct.pack("<II", 3, 4) + b"\x00\x00\x00\x00" + crx_zip)
    write_bytes(
        base / "sample.1.0.0.nupkg",
        make_zip_bytes([
            ("Sample.nuspec", b"<package><metadata><id>Sample</id><version>1.0.0</version></metadata></package>\n"),
            ("lib/net8.0/Sample.xml", b"<doc><assembly><name>Sample</name></assembly></doc>\n"),
        ]),
    )

    # TAR & Compressed TAR (13)
    tar_bytes = make_tar_bytes(common_entries)
    write_bytes(base / "sample.tar", tar_bytes)
    gz_tar = gzip.compress(tar_bytes, mtime=1796198400)
    write_bytes(base / "sample.tar.gz", gz_tar)
    write_bytes(base / "sample.tgz", gz_tar)
    bz2_tar = bz2.compress(tar_bytes)
    write_bytes(base / "sample.tar.bz2", bz2_tar)
    write_bytes(base / "sample.tbz2", bz2_tar)
    write_bytes(base / "sample.tbz", bz2_tar)
    xz_tar = lzma.compress(tar_bytes, format=lzma.FORMAT_XZ)
    write_bytes(base / "sample.tar.xz", xz_tar)
    write_bytes(base / "sample.txz", xz_tar)
    lzma_tar = lzma.compress(tar_bytes, format=lzma.FORMAT_ALONE)
    write_bytes(base / "sample.tar.lzma", lzma_tar)
    write_bytes(base / "sample.tlz", lzma_tar)
    write_bytes(base / "sample.tar.lz", make_lzip(tar_bytes))
    z_tar = make_compress_z(tar_bytes)
    write_bytes(base / "sample.tar.Z", z_tar)
    write_bytes(base / "sample.taz", z_tar)

    # Single-file Compression (8)
    raw_payload = (
        b"Preview Plus single-stream compressed payload.\n"
        b"Line 02: Used to verify .gz, .gzip, .bz2, .bzip2, .xz, .lzma, .lz, and .Z.\n"
    ) * 6
    write_bytes(base / "sample-notes.txt.gz", gzip.compress(raw_payload, mtime=1796198400))
    write_bytes(base / "sample-notes.txt.gzip", gzip.compress(raw_payload, mtime=1796198400))
    write_bytes(base / "sample-notes.txt.bz2", bz2.compress(raw_payload))
    write_bytes(base / "sample-notes.txt.bzip2", bz2.compress(raw_payload))
    write_bytes(base / "sample-notes.txt.xz", lzma.compress(raw_payload, format=lzma.FORMAT_XZ))
    write_bytes(base / "sample-notes.txt.lzma", lzma.compress(raw_payload, format=lzma.FORMAT_ALONE))
    write_bytes(base / "sample-notes.txt.lz", make_lzip(raw_payload))
    write_bytes(base / "sample-notes.txt.Z", make_compress_z(raw_payload))

    # Other Archives & Packages (11)
    write_bytes(base / "sample.rar", make_rar4_bytes(common_entries))
    write_bytes(base / "sample.7z", make_bsdtar_archive(common_entries, "7zip"))
    write_bytes(base / "sample.pkg", make_pkg_bytes([("usr/local/share/preview-plus-sample/README.txt", b"Hello from macOS PKG!\n")]))
    write_bytes(base / "sample.xar", make_bsdtar_archive(common_entries, "xar"))
    write_bytes(base / "sample.iso", make_bsdtar_archive(common_entries, "iso9660"))
    write_bytes(base / "sample.deb", make_deb_bytes([("./usr/share/doc/sample/README.txt", b"Hello from DEB!\n"), ("./usr/bin/sample", b"#!/bin/sh\necho deb\n")]))
    write_bytes(base / "sample.rpm", make_rpm_bytes([("./usr/share/doc/sample/README.txt", b"Hello from RPM!\n"), ("./usr/bin/sample", b"#!/bin/sh\necho rpm\n")]))
    write_bytes(base / "sample.cab", make_cab_bytes([("docs/readme.txt", b"Hello CAB!\n"), ("info.txt", b"Cabinet sample\n")]))
    write_bytes(base / "sample.cpio", make_bsdtar_archive(common_entries, "cpio"))
    lha_bytes = make_lha_bytes([("docs/readme.txt", b"Hello LHA!\n"), ("hello.txt", b"LZH test\n")])
    write_bytes(base / "sample.lha", lha_bytes)
    write_bytes(base / "sample.lzh", lha_bytes)


# ---------------------------------------------------------------------------
# 2. Markdown, Mermaid & Jupyter Notebook
# ---------------------------------------------------------------------------


def generate_markdown(png_bytes: bytes) -> None:
    base = OUT_DIR / "02_Markdown"
    base.mkdir(parents=True, exist_ok=True)

    showcase_md = """---
title: Preview Plus Markdown Showcase
author: Preview Plus
date: 2026-12-02
tags: [markdown, katex, mermaid]
---

# Preview Plus Markdown Showcase

This document exercises **GFM**, ==highlighted text==, footnotes[^1], inline math $E = mc^2$, display math, syntax-highlighted code fences, and embedded Mermaid diagrams.

## Task List & Table

- [x] YAML frontmatter rendering
- [x] KaTeX math blocks
- [x] Mermaid / Pele diagram rendering
- [ ] Custom theme preview

| Feature | Extension | Engine |
| :--- | :--- | :--- |
| Markdown | `.md`, `.mdx` | swift-markdown + Highlight.js |
| Math | `$...$`, `$$...$$` | KaTeX |
| Diagrams | `.mmd`, `.mermaid` | Pele |

## Display Math

$$
\\int_{-\\infty}^{\\infty} e^{-x^2}\\,dx = \\sqrt{\\pi}
$$

## Code Fence

```swift
struct PreviewDocument: Sendable {
    let title: String
    let byteCount: Int
}
```

## Embedded Mermaid Diagram

```mermaid
flowchart LR
    File["Select File"] --> Space["Press Space"]
    Space --> QL["Quick Look Extension"]
    QL --> View["Rendered Preview"]
```

[^1]: Footnotes are automatically linked and formatted by Preview Plus.
"""
    write_text(base / "sample.md", showcase_md)

    for ext in ["markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "mdtext"]:
        write_text(
            base / f"sample.{ext}",
            f"# Sample `.{ext}` Document\n\nPreview Plus supports `.{ext}` via `MarkdownQuickLook`.\n\n- **Bold**, *italic*, `inline code`, and ==highlight==\n- Math: $a^2 + b^2 = c^2$\n",
        )

    write_text(
        base / "sample.mdx",
        """import { Callout } from './components/Callout'

# MDX Document Preview

MDX combines Markdown with JSX syntax and KaTeX math ($\\nabla \\cdot \\mathbf{E} = \\frac{\\rho}{\\varepsilon_0}$).

<Callout type="info">
  Preview Plus renders `.mdx` files cleanly in Quick Look.
</Callout>

```tsx
export function DemoBadge({ label }: { label: string }) {
  return <span className="badge">{label}</span>;
}
```
""",
    )

    write_text(
        base / "sample-flowchart.mmd",
        """flowchart TD
    Start(["Finder Selection"]) --> Check{"Target Type?"}
    Check -->|Folder / Archive| AF["ArchiveFolderQuickLook"]
    Check -->|Markdown / Mermaid / Notebook| MD["MarkdownQuickLook"]
    Check -->|Source Code / Config| CD["CodeQuickLook"]
    Check -->|JSON / Plist / TSV / SQLite| DT["DataQuickLook"]
""",
    )

    write_text(
        base / "sample-sequence.mermaid",
        """sequenceDiagram
    participant User
    participant Finder
    participant QuickLook as MarkdownQuickLook
    User->>Finder: Press Space on .mermaid
    Finder->>QuickLook: preparePreviewOfFile(at:)
    QuickLook-->>User: Interactive SVG Diagram
""",
    )

    png_b64 = base64.b64encode(png_bytes).decode("ascii")
    svg_xml = (
        '<svg xmlns="http://www.w3.org/2000/svg" width="240" height="80" viewBox="0 0 240 80">'
        '<rect width="240" height="80" rx="8" fill="#1e293b"/>'
        '<circle cx="48" cy="40" r="22" fill="#38bdf8"/>'
        '<rect x="90" y="22" width="120" height="14" rx="4" fill="#e2e8f0"/>'
        '<rect x="90" y="44" width="84" height="12" rx="4" fill="#94a3b8"/>'
        "</svg>"
    )
    notebook = {
        "nbformat": 4,
        "nbformat_minor": 5,
        "metadata": {
            "kernelspec": {
                "display_name": "Python 3 (ipykernel)",
                "language": "python",
                "name": "python3",
            },
            "language_info": {"name": "python", "version": "3.12.0"},
        },
        "cells": [
            {
                "cell_type": "markdown",
                "metadata": {},
                "source": [
                    "# Jupyter Notebook Preview\n",
                    "\n",
                    "Supports markdown cells, KaTeX math ($\\sum_{i=1}^n i = \\frac{n(n+1)}{2}$), and embedded cell attachments:\n",
                    "\n",
                    "![Embedded PNG Attachment](attachment:chart.png)\n",
                ],
                "attachments": {"chart.png": {"image/png": png_b64}},
            },
            {
                "cell_type": "raw",
                "metadata": {},
                "source": ["Raw NBConvert cell: preserved verbatim without Markdown formatting.\n"],
            },
            {
                "cell_type": "code",
                "execution_count": 1,
                "metadata": {},
                "source": [
                    "import math\n",
                    "values = [round(math.sin(x / 4), 3) for x in range(5)]\n",
                    "print('Computed:', values)\n",
                ],
                "outputs": [
                    {
                        "output_type": "stream",
                        "name": "stdout",
                        "text": ["\x1b[32mComputed:\x1b[0m [0.0, 0.247, 0.479, 0.682, 0.841]\n"],
                    },
                    {
                        "output_type": "execute_result",
                        "execution_count": 1,
                        "metadata": {},
                        "data": {
                            "text/html": [
                                "<table border=\"1\" class=\"dataframe\"><thead><tr><th>x</th><th>sin(x/4)</th></tr></thead>"
                                "<tbody><tr><td>0</td><td>0.000</td></tr><tr><td>1</td><td>0.247</td></tr><tr><td>2</td><td>0.479</td></tr></tbody></table>"
                            ],
                            "text/plain": ["   x  sin(x/4)\n0  0     0.000"],
                        },
                    },
                ],
            },
            {
                "cell_type": "code",
                "execution_count": 2,
                "metadata": {},
                "source": ["# Display PNG, SVG, and LaTeX outputs\n", "display(figure, equation)\n"],
                "outputs": [
                    {"output_type": "display_data", "metadata": {}, "data": {"image/png": png_b64, "text/plain": ["<PNG Figure>"]}},
                    {"output_type": "display_data", "metadata": {}, "data": {"image/svg+xml": svg_xml, "text/plain": ["<SVG Figure>"]}},
                    {"output_type": "display_data", "metadata": {}, "data": {"text/latex": ["$$\\mathcal{L}(\\theta) = -\\sum_i y_i \\log \\hat{y}_i$$"], "text/plain": ["LaTeX equation"]}},
                ],
            },
            {
                "cell_type": "code",
                "execution_count": 3,
                "metadata": {},
                "source": ["1 / 0\n"],
                "outputs": [
                    {
                        "output_type": "error",
                        "ename": "ZeroDivisionError",
                        "evalue": "division by zero",
                        "traceback": [
                            "\x1b[31mZeroDivisionError\x1b[0m: division by zero",
                        ],
                    }
                ],
            },
        ],
    }
    write_text(base / "sample-analysis.ipynb", json.dumps(notebook, indent=2) + "\n")


# ---------------------------------------------------------------------------
# 3. Code, Configs, Shaders, Docs, Subtitles & Special Filenames (143 files)
# ---------------------------------------------------------------------------


def generate_code() -> None:
    base = OUT_DIR / "03_Code"

    languages: dict[str, str] = {
        "sample.swift": """import Foundation

// Swift sample for Preview Plus
actor PreviewCounter {
    private var count: Int = 0

    func increment(by step: Int = 1) -> Int {
        count += step
        return count
    }
}
""",
        "sample.c": """#include <stdio.h>
#include <stdint.h>

/* C sample */
static uint32_t add_u32(uint32_t a, uint32_t b) {
    return a + b;
}

int main(void) {
    printf("sum=%u\\n", add_u32(20, 22));
    return 0;
}
""",
        "sample.h": """#ifndef PREVIEW_SAMPLE_H
#define PREVIEW_SAMPLE_H

#include <stddef.h>

typedef struct {
    const char *name;
    size_t length;
} SampleSlice;

void sample_log(const SampleSlice *slice);

#endif
""",
        "sample.cpp": """#include <iostream>
#include <vector>
#include <string>

namespace preview {
struct Entry {
    std::string name;
    int size;
};
}

int main() {
    std::vector<preview::Entry> items{{"README.md", 128}};
    for (const auto& item : items) {
        std::cout << item.name << ": " << item.size << "\\n";
    }
    return 0;
}
""",
        "sample.cc": """#include <string_view>

constexpr int double_value(int x) noexcept {
    return x * 2;
}

int sample_cc_entry(std::string_view tag) {
    return tag.empty() ? 0 : double_value(21);
}
""",
        "sample.cxx": """#include <memory>
#include <string>

class Buffer {
public:
    explicit Buffer(std::string data) : data_(std::move(data)) {}
    const std::string& data() const noexcept { return data_; }
private:
    std::string data_;
};
""",
        "sample.hpp": """#pragma once
#include <string>

template <typename T>
struct Box {
    T value;
    std::string label;
};
""",
        "sample.hh": """#ifndef SAMPLE_HH
#define SAMPLE_HH

inline constexpr int kMaxPreviewLines = 1000;

#endif
""",
        "sample.hxx": """#pragma once

namespace preview_plus {
struct Version {
    int major = 1;
    int minor = 0;
};
}
""",
        "sample.m": """#import <Foundation/Foundation.h>

@interface SampleGreeter : NSObject
@property (nonatomic, copy) NSString *name;
- (NSString *)greet;
@end

@implementation SampleGreeter
- (NSString *)greet {
    return [NSString stringWithFormat:@"Hello, %@", self.name ?: @"World"];
}
@end
""",
        "sample.mm": """#import <Foundation/Foundation.h>
#include <vector>

NSArray<NSNumber *> *sampleSquares(int count) {
    std::vector<int> raw;
    for (int i = 0; i < count; ++i) {
        raw.push_back(i * i);
    }
    NSMutableArray<NSNumber *> *result = [NSMutableArray array];
    for (int v : raw) {
        [result addObject:@(v)];
    }
    return result;
}
""",
        "sample.cs": """using System;

namespace PreviewPlus.Sample
{
    public sealed record FileEntry(string Name, long Size);

    public static class Program
    {
        public static void Main()
        {
            var entry = new FileEntry("sample.cs", 256);
            Console.WriteLine($"{entry.Name}: {entry.Size}");
        }
    }
}
""",
        "sample.java": """package app.previewplus.sample;

import java.util.List;

public final class SampleRunner {
    public record Item(String name, int count) {}

    public static void main(String[] args) {
        var items = List.of(new Item("java", 1));
        items.forEach(System.out::println);
    }
}
""",
        "sample.kt": """package app.previewplus.sample

data class PreviewItem(val title: String, val sizeBytes: Long)

fun formatItem(item: PreviewItem): String {
    return "${item.title} (${item.sizeBytes} B)"
}
""",
        "sample.kts": """// Kotlin Script (.kts)
val targets = listOf("ArchiveFolder", "Markdown", "Code", "Data")
targets.forEachIndexed { index, name ->
    println("${index + 1}. $name")
}
""",
        "sample.go": """package main

import "fmt"

type Extension struct {
    Name string
    Kind string
}

func main() {
    ext := Extension{Name: "CodeQuickLook", Kind: "appex"}
    fmt.Printf("%s (%s)\\n", ext.Name, ext.Kind)
}
""",
        "sample.rs": """#[derive(Debug)]
struct Sample<'a> {
    name: &'a str,
    bytes: usize,
}

fn longest<'a>(x: &'a str, y: &'a str) -> &'a str {
    if x.len() >= y.len() { x } else { y }
}

fn main() {
    let s = Sample { name: longest("rust", "go"), bytes: 42 };
    println!("{s:?}");
}
""",
        "sample.py": """from dataclasses import dataclass
from typing import Optional


@dataclass(frozen=True)
class PreviewSummary:
    name: str
    lines: int
    language: Optional[str] = None


def summarize(name: str, text: str) -> PreviewSummary:
    return PreviewSummary(name=name, lines=len(text.splitlines()), language="python")
""",
        "sample.pyi": """from typing import Optional

class PreviewSummary:
    name: str
    lines: int
    language: Optional[str]
    def __init__(self, name: str, lines: int, language: Optional[str] = ...) -> None: ...

def summarize(name: str, text: str) -> PreviewSummary: ...
""",
        "sample.rb": """# Ruby sample
module PreviewPlus
  class Formatter
    attr_reader :name

    def initialize(name)
      @name = name
    end

    def call
      "Previewing #{@name}"
    end
  end
end
""",
        "sample.pl": """#!/usr/bin/env perl
use strict;
use warnings;

my @extensions = qw(pl pm sh py);
for my $ext (@extensions) {
    print "Supported: .$ext\\n";
}
""",
        "sample.pm": """package PreviewPlus::Sample;
use strict;
use warnings;

sub describe {
    my ($self, $name) = @_;
    return "Module preview for $name";
}

1;
""",
        "sample.php": """<?php
declare(strict_types=1);

final class PreviewBadge {
    public function __construct(
        public readonly string $label,
        public readonly int $count,
    ) {}
}

$badge = new PreviewBadge('PHP', 83);
echo $badge->label . ': ' . $badge->count . PHP_EOL;
""",
        "sample.lua": """-- Lua sample
local Preview = {}

function Preview.greet(target)
    if target == nil then
        return "Hello, Preview Plus!"
    end
    return string.format("Previewing %s", target)
end

return Preview
""",
        "sample.r": """# R statistical script sample
metrics <- data.frame(
  extension = c("Archive", "Markdown", "Code", "Data"),
  latency_ms = c(12.4, 28.1, 9.8, 14.2)
)

mean_latency <- mean(metrics$latency_ms)
print(mean_latency)
""",
        "sample.dart": """import 'dart:async';

Future<String> loadPreviewLabel(String ext) async {
  return 'Preview Plus: .$ext';
}

void main() async {
  final label = await loadPreviewLabel('dart');
  print(label);
}
""",
        "sample.scala": """package app.previewplus

enum PreviewKind:
  case Folder, Archive, Markdown, Code, Data

@main def run(): Unit =
  val kind = PreviewKind.Code
  println(s"Selected: $kind")
""",
        "sample.zig": """const std = @import("std");

pub fn add(a: i32, b: i32) i32 {
    return a + b;
}

test "basic addition" {
    try std.testing.expectEqual(@as(i32, 42), add(20, 22));
}
""",
        "sample.ex": """defmodule PreviewPlus.Formatter do
  @moduledoc "Elixir module sample"

  def format_size(bytes) when is_integer(bytes) do
    "#{bytes} B"
  end
end
""",
        "sample.exs": """# Elixir script (.exs)
items = ["Archive", "Markdown", "Code", "Data"]
Enum.each(items, fn item -> IO.puts("Extension: #{item}") end)
""",
        "sample.erl": """-module(sample).
-export([greet/1]).

greet(Name) ->
    lists:flatten(io_lib:format("Hello, ~s!", [Name])).
""",
        "sample.hs": """module PreviewSample (formatSummary) where

data Summary = Summary
  { fileName :: String
  , lineCount :: Int
  } deriving (Show, Eq)

formatSummary :: Summary -> String
formatSummary s = fileName s ++ " (" ++ show (lineCount s) ++ " lines)"
""",
        "sample.ml": """(* OCaml implementation *)
type preview_kind = Folder | Archive | Markdown | Code | Data

let label_of = function
  | Folder -> "FOLDER"
  | Archive -> "ARCHIVE"
  | Markdown -> "MARKDOWN"
  | Code -> "CODE"
  | Data -> "DATA"
""",
        "sample.mli": """(** OCaml interface (.mli) *)
type preview_kind = Folder | Archive | Markdown | Code | Data

val label_of : preview_kind -> string
""",
        "sample.clj": """(ns preview-plus.sample
  (:require [clojure.string :as str]))

;; Clojure sample
(defn format-badge [ext]
  (str/upper-case (name ext)))

(comment
  (format-badge :clojure))
""",
        "sample.cljs": """(ns preview-plus.web)

(defn render-title [title]
  (str "Preview Plus — " title))
""",
        "sample.groovy": """class PreviewTask {
    String name
    int priority = 1

    String describe() {
        return "${name} (p${priority})"
    }
}

println new PreviewTask(name: 'CodeQuickLook').describe()
""",
        "build.gradle": """plugins {
    id 'java'
}

group = 'app.previewplus'
version = '1.0.0'

repositories {
    mavenCentral()
}

dependencies {
    implementation 'org.slf4j:slf4j-api:2.0.12'
}
""",
        "sample.sh": """#!/bin/sh
set -eu

NAME="${1:-PreviewPlus}"
echo "Checking $NAME"
""",
        "sample.bash": """#!/usr/bin/env bash
set -euo pipefail

items=("archive" "markdown" "code" "data")
for item in "${items[@]}"; do
    printf "target: %s\\n" "$item"
done
""",
        "sample.zsh": """#!/usr/bin/env zsh
setopt err_exit no_unset

local -a exts=(swift ts py go rs)
for ext in $exts; do
    print -r -- ".$ext"
done
""",
        "sample.fish": """#!/usr/bin/env fish
set -l targets Archive Markdown Code Data
for t in $targets
    echo "Preview Plus -> $t"
end
""",
        "sample.ps1": """# PowerShell sample
param(
    [string]$Target = "PreviewPlus"
)

$extensions = @("swift", "ps1", "json")
foreach ($ext in $extensions) {
    Write-Output "$Target supports .$ext"
}
""",
        "sample.bat": """@echo off
REM Windows Batch Script sample
set APP_NAME=PreviewPlus
echo Building %APP_NAME%
if exist README.md echo Found README.md
""",
        "sample.cmd": """@echo off
setlocal
set MODE=Release
echo Running %MODE% verification
endlocal
""",
        "sample.vim": """" Vim script sample
set number
set tabstop=4

function! PreviewBanner(name) abort
    return 'Preview Plus: ' . a:name
endfunction
""",
        "sample.jq": """# jq filter sample
.items
| map(select(.enabled == true))
| map({id: .id, label: (.name | ascii_upcase)})
""",
        "sample.awk": """# AWK script sample
BEGIN {
    FS = "\\t"
    total = 0
}
NR > 1 {
    total += $3
}
END {
    printf "Total=%d\\n", total
}
""",
        "sample.wat": """(module
  (func $add (param $lhs i32) (param $rhs i32) (result i32)
    local.get $lhs
    local.get $rhs
    i32.add)
  (export "add" (func $add))
)
""",
        "sample.sql": """-- SQL sample query
CREATE TABLE IF NOT EXISTS preview_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    extension VARCHAR(16) NOT NULL,
    category TEXT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

SELECT category, COUNT(*) AS total
FROM preview_items
GROUP BY category
ORDER BY total DESC;
""",
    }

    web_and_markup: dict[str, str] = {
        "sample.js": """// JavaScript sample
export function formatBytes(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    return `${(bytes / 1024).toFixed(1)} KB`;
}
""",
        "sample.mjs": """// ES Module (.mjs)
import { readFile } from 'node:fs/promises';

export async function loadManifest(path) {
    const raw = await readFile(path, 'utf8');
    return JSON.parse(raw);
}
""",
        "sample.cjs": """// CommonJS (.cjs)
const path = require('node:path');

module.exports = {
    resolveSample(name) {
        return path.join(__dirname, name);
    },
};
""",
        "sample.jsx": """import React from 'react';

export function StatusPill({ label, active }) {
    return (
        <span className={active ? 'pill active' : 'pill'}>
            {label}
        </span>
    );
}
""",
        "sample.ts": """// TypeScript source (distinct from MPEG-TS)
export interface PreviewTarget {
    readonly id: string;
    readonly extension: string;
    readonly enabled: boolean;
}

export function describeTarget(target: PreviewTarget): string {
    return `${target.id}: .${target.extension}`;
}
""",
        "sample.mts": """// TypeScript ES Module (.mts)
export type ExtensionGroup = 'archive' | 'markdown' | 'code' | 'data';

export const DEFAULT_GROUP: ExtensionGroup = 'code';
""",
        "sample.cts": """// TypeScript CommonJS (.cts)
export interface BuildInfo {
    version: string;
}

export const buildInfo: BuildInfo = { version: '0.0.3' };
""",
        "sample.tsx": """import React from 'react';

interface CardProps {
    title: string;
    badge: string;
}

export const ExtensionCard: React.FC<CardProps> = ({ title, badge }) => (
    <section className="card">
        <h3>{title}</h3>
        <code>{badge}</code>
    </section>
);
""",
        "sample.xml": """<?xml version="1.0" encoding="UTF-8"?>
<previewPlus version="1.0">
    <extension id="code" languageCount="60+" />
    <extension id="data" formats="json,plist,tsv,sqlite" />
</previewPlus>
""",
        "sample.xsl": """<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
    <xsl:template match="/">
        <html><body><xsl:apply-templates /></body></html>
    </xsl:template>
</xsl:stylesheet>
""",
        "sample.xslt": """<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
    <xsl:output method="xml" indent="yes" />
    <xsl:template match="/">
        <previewPlus><xsl:apply-templates /></previewPlus>
    </xsl:template>
</xsl:stylesheet>
""",
        "sample.css": """/* CSS sample */
:root {
    --accent: #0a84ff;
    --surface: #ffffff;
}

.preview-card {
    background: var(--surface);
    border: 1px solid color-mix(in srgb, var(--accent) 25%, transparent);
    border-radius: 8px;
}
""",
        "sample.scss": """// SCSS sample
$radius: 10px;
$accent: #2563eb;

.badge {
    border-radius: $radius;
    color: $accent;
    &:hover { opacity: 0.85; }
}
""",
        "sample.sass": """// Indented Sass sample
$font-stack: -apple-system, sans-serif
$primary: #0f766e

.panel
  font-family: $font-stack
  color: $primary
""",
        "sample.less": """// Less sample
@panel-bg: #f8fafc;
@border-color: #cbd5e1;

.preview-box {
    background: @panel-bg;
    border: 1px solid @border-color;
}
""",
        "sample.vue": """<script setup lang="ts">
import { ref } from 'vue';
const count = ref(0);
</script>

<template>
    <button type="button" @click="count++">Count: {{ count }}</button>
</template>

<style scoped>
button { font-weight: 600; }
</style>
""",
        "sample.svelte": """<script lang="ts">
    let name = 'Preview Plus';
</script>

<main>
    <h1>Hello {name}</h1>
</main>

<style>
    h1 { color: #ff3e00; }
</style>
""",
        "sample.astro": """---
const title = "Preview Plus Astro Sample";
const items = ["Fast", "Lightweight", "Native"];
---

<html lang="en">
    <body>
        <h1>{title}</h1>
        <ul>{items.map((item) => <li>{item}</li>)}</ul>
    </body>
</html>
""",
    }

    config_and_build: dict[str, str] = {
        "sample.yaml": """# YAML configuration sample
app:
  name: Preview Plus
  color: "#0A84FF" # inline comment
  extensions:
    - archive
    - markdown
    - code
    - data
  enabled: true
""",
        "sample.yml": """name: preview-plus-ci
on:
  push:
    branches: [main]
jobs:
  test:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4
""",
        "sample.toml": """# TOML manifest sample
[package]
name = "preview-plus"
version = "0.0.3"
edition = "2024"

[features]
quicklook = true
max_rows = 1000
""",
        "sample.hcl": """# HCL configuration
locals {
  project = "preview-plus"
  targets = ["archive", "markdown", "code", "data"]
}

block "settings" {
  sandbox = true
}
""",
        "sample.tf": """terraform {
  required_version = ">= 1.8.0"
}

variable "environment" {
  type    = string
  default = "staging"
}

resource "null_resource" "sample" {
  triggers = {
    env = var.environment
  }
}
""",
        "sample.tfvars": """environment = "production"
enable_logging = true
max_workers = 4
""",
        "sample.ini": """[general]
appearance = system
show_hidden_files = false

[limits]
max_text_bytes = 2097152
max_sqlite_rows = 500
""",
        "sample.cfg": """[preview]
tab_width = 4
line_numbers = true
word_wrap = false
""",
        "sample.conf": """# Nginx-style config
server_name previewplus.local
worker_connections 1024
gzip on
""",
        "sample.env": """# Environment variables
APP_ENV=development
LOG_LEVEL=debug
API_BASE_URL=https://api.example.com/v1
""",
        "sample.properties": """# Java properties file
app.name=Preview Plus
app.version=0.0.3
preview.lineNumbers=true
""",
        "sample.dockerfile": """FROM swift:6.0-noble AS builder
WORKDIR /app
COPY . .
RUN swift build -c release
CMD ["./App"]
""",
        "sample.makefile": """.PHONY: test clean

test:
\txcodebuild -project PreviewPlus.xcodeproj -scheme PreviewPlus test

clean:
\trm -rf build/DerivedData
""",
        "sample.mk": """CC := clang
CFLAGS := -Wall -Wextra -O2

all: sample.o
\t$(CC) $(CFLAGS) -o sample sample.o
""",
        "sample.make": """.PHONY: build
build:
\t@echo "Building with .make"
""",
        "sample.mak": """# NMAKE / generic .mak rules
TARGET = preview_sample
all:
\t@echo $(TARGET)
""",
        "sample.gmk": """# GNU Make include (.gmk)
ifeq ($(DEBUG),1)
CFLAGS += -O0 -g
endif
""",
        "sample.cmake": """cmake_minimum_required(VERSION 3.28)
project(PreviewSample LANGUAGES CXX)

add_executable(preview_sample main.cpp)
target_compile_features(preview_sample PRIVATE cxx_std_20)
""",
        "sample.xcconfig": """MARKETING_VERSION = 0.0.3
CURRENT_PROJECT_VERSION = 3
SWIFT_VERSION = 6.0
MACOSX_DEPLOYMENT_TARGET = 15.0
""",
        "sample.entitlements": """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
</dict>
</plist>
""",
        "project.pbxproj": """// !$*UTF8*$!
{
    archiveVersion = 1;
    objectVersion = 77;
    objects = {
        /* Sample PBXProject snippet */
    };
}
""",
        "Localizable.strings": """/* Localizable strings sample */
"Quick Look Extensions" = "Quick Look 확장";
"Copy" = "복사";
"Copied" = "복사됨";
""",
        "sample.diff": """diff --git a/README.md b/README.md
index 1234567..89abcdef 100644
--- a/README.md
+++ b/README.md
@@ -1,3 +1,4 @@
 # Preview Plus
-Old description line
+New description line
+Added Quick Look support summary
""",
        "sample.patch": """From: Preview Plus <dev@previewplus.app>
Subject: [PATCH] Add sample patch file

--- a/Sources/App.swift
+++ b/Sources/App.swift
@@ -10,2 +10,3 @@ struct App {
-    let debug = false
+    let debug = true
+    let version = "0.0.3"
 }
""",
        "sample.log": """2026-12-02T09:00:00Z INFO  PreviewPlus launched (v0.0.3)
2026-12-02T09:00:01Z WARN  Large file truncated to 2.0 MB preview limit
2026-12-02T09:00:02Z ERROR Failed to open /tmp/missing.sqlite: ENOENT
2026-12-02T09:00:03Z INFO  Recovered cleanly
""",
    }

    shaders_and_dsl: dict[str, str] = {
        "sample.metal": """#include <metal_stdlib>
using namespace metal;

kernel void invertColor(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    float4 color = inTex.read(gid);
    outTex.write(float4(1.0 - color.rgb, color.a), gid);
}
""",
        "sample.glsl": """#version 450 core
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 fragColor;
uniform float u_time;

void main() {
    fragColor = vec4(v_uv, 0.5 + 0.5 * sin(u_time), 1.0);
}
""",
        "sample.hlsl": """cbuffer FrameConstants : register(b0) {
    float4x4 ViewProj;
    float Time;
};

float4 PSMain(float2 uv : TEXCOORD0) : SV_TARGET {
    return float4(uv.x, uv.y, abs(sin(Time)), 1.0);
}
""",
        "sample.wgsl": """struct Uniforms {
    time: f32,
};
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    return vec4<f32>(uv, 0.5 + 0.5 * sin(uniforms.time), 1.0);
}
""",
        "sample.graphql": """type PreviewExtension {
  id: ID!
  name: String!
  supportedCount: Int!
}

type Query {
  extensions: [PreviewExtension!]!
}
""",
        "sample.gql": """query ListExtensions {
  extensions {
    id
    name
    supportedCount
  }
}
""",
        "sample.proto": """syntax = "proto3";
package previewplus.v1;

message FileDescriptor {
  string path = 1;
  int64 byte_size = 2;
  bool is_directory = 3;
}

service PreviewService {
  rpc Inspect (FileDescriptor) returns (FileDescriptor);
}
""",
        "schema.prisma": """datasource db {
  provider = "sqlite"
  url      = env("DATABASE_URL")
}

generator client {
  provider = "prisma-client-js"
}

model SampleRecord {
  id        Int      @id @default(autoincrement())
  extension String   @unique
  enabled   Boolean  @default(true)
  createdAt DateTime @default(now())
}
""",
        "sample.nix": """{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  name = "preview-plus-dev";
  packages = [ pkgs.python3 pkgs.sqlite ];
}
""",
        "sample.cue": """package previewplus

#Extension: {
    id:        string
    group:     "archive" | "markdown" | "code" | "data"
    enabled:   bool | *true
}

code: #Extension & {
    id:    "code"
    group: "code"
}
""",
        "sample.sol": """// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract SampleRegistry {
    mapping(string => bool) public supported;

    function register(string calldata ext) external {
        supported[ext] = true;
    }
}
""",
        "sample.thrift": """namespace swift PreviewPlus

struct PreviewMetadata {
  1: required string filename,
  2: optional i64 sizeBytes,
}

service PreviewInspector {
  PreviewMetadata inspect(1: string path)
}
""",
        "sample.fbs": """namespace PreviewPlus.Flat;

table PreviewItem {
  id: uint64;
  name: string;
  size: int64 = 0;
}

root_type PreviewItem;
""",
    }

    docs_http_subtitles: dict[str, str] = {
        "sample.tex": """% LaTeX sample
\\documentclass{article}
\\begin{document}
\\section{Preview Plus}
Supports \\LaTeX{} source highlighting with $E = mc^2$.
\\end{document}
""",
        "sample.bib": """@article{previewplus2026,
  author  = {Preview Plus Team},
  title   = {Lightweight Quick Look Extensions for macOS},
  journal = {macOS Developer Notes},
  year    = {2026},
}
""",
        "sample.rst": """Preview Plus reStructuredText
=============================

- Fast Quick Look preview
- Clean typography

.. code-block:: python

   print("Hello reST")
""",
        "sample.adoc": """= Preview Plus AsciiDoc Sample
:toc:

== Features

* Fast syntax highlighting
* Clean Quick Look integration

[source,swift]
----
let ready = true
----
""",
        "sample.org": """#+TITLE: Preview Plus Org Mode
#+AUTHOR: Preview Plus

* Tasks
** DONE Verify CodeQuickLook extensions
** TODO Test in Finder with Spacebar
""",
        "sample.typ": """#set page(width: 12cm, height: auto)

= Preview Plus Typst Sample

let count = 4
Typst markup with $a^2 + b^2 = c^2$.
""",
        "sample.http": """### List Preview Samples
GET https://api.example.com/v1/samples?limit=10
Accept: application/json
Authorization: Bearer {{token}}

### Create Sample
POST https://api.example.com/v1/samples
Content-Type: application/json

{
  "extension": "http"
}
""",
        "sample.rest": """### Health Check
GET https://localhost:8443/healthz
X-Client: PreviewPlus/0.0.3
""",
        "sample.srt": """1
00:00:00,500 --> 00:00:03,200
Welcome to <b>Preview Plus</b>.

2
00:00:03,600 --> 00:00:06,800
Press Space in Finder to preview subtitles.
""",
        "sample.vtt": """WEBVTT

00:00:00.500 --> 00:00:03.200
Welcome to Preview Plus WebVTT.

00:00:03.600 --> 00:00:06.800
Subtitles highlight cues, timestamps, and markup tags.
""",
        "sample.ass": """[Script Info]
Title: Preview Plus ASS Sample
ScriptType: v4.00+

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\b1}Preview Plus{\\b0} ASS Subtitle
""",
        "sample.ssa": """[Script Info]
Title: Preview Plus SSA Sample
ScriptType: v4.00

[Events]
Format: Marked, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: Marked=0,0:00:01.00,0:00:04.00,Default,NTP,0,0,0,,Preview Plus SSA Subtitle
""",
        "sample.lrc": """[ti:Preview Plus Theme]
[ar:Sample Artist]
[00:01.50]First line of synchronized lyrics
[00:05.25]Second line of synchronized lyrics
""",
    }

    special_filenames: dict[str, str] = {
        "Makefile": ".PHONY: all\nall:\n\t@echo \"Building Preview Plus samples\"\n",
        "GNUmakefile": ".PHONY: check\ncheck:\n\t@echo \"GNUmakefile detected\"\n",
    }

    groups: list[tuple[str, dict[str, str]]] = [
        ("Languages", languages),
        ("WebAndMarkup", web_and_markup),
        ("ConfigAndBuild", config_and_build),
        ("ShadersAndDSL", shaders_and_dsl),
        ("DocsHTTPSubtitles", docs_http_subtitles),
        ("SpecialFilenames", special_filenames),
    ]
    for folder_name, mapping in groups:
        for fname, content in mapping.items():
            write_text(base / folder_name / fname, content)


# ---------------------------------------------------------------------------
# 4. Structured Data, Plists, Tables, SQLite & Provisioning Profiles (28 files)
# ---------------------------------------------------------------------------


def make_sqlite_db(path: Path, variant: str, png_bytes: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        path.unlink()
    conn = sqlite3.connect(str(path))
    try:
        conn.execute("PRAGMA journal_mode=DELETE;")
        if variant == "gpkg":
            conn.executescript(
                """
                CREATE TABLE gpkg_spatial_ref_sys (
                    srs_name TEXT NOT NULL,
                    srs_id INTEGER NOT NULL PRIMARY KEY,
                    organization TEXT NOT NULL,
                    organization_coordsys_id INTEGER NOT NULL,
                    definition TEXT NOT NULL
                );
                INSERT INTO gpkg_spatial_ref_sys VALUES
                    ('WGS 84 geodetic', 4326, 'EPSG', 4326, 'GEOGCS["WGS 84"]');
                CREATE TABLE gpkg_contents (
                    table_name TEXT NOT NULL PRIMARY KEY,
                    data_type TEXT NOT NULL,
                    identifier TEXT,
                    min_x REAL,
                    min_y REAL,
                    max_x REAL,
                    max_y REAL
                );
                INSERT INTO gpkg_contents VALUES
                    ('landmarks', 'features', 'Seoul Landmarks', 126.9, 37.5, 127.1, 37.6);
                CREATE TABLE landmarks (
                    fid INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    latitude REAL,
                    longitude REAL,
                    geom BLOB,
                    note TEXT
                );
                INSERT INTO landmarks (name, latitude, longitude, geom, note) VALUES
                    ('Gyeongbokgung', 37.5796, 126.9770, X'47500001E6100000', 'Royal Palace'),
                    ('Namsan Tower', 37.5512, 126.9882, X'47500001E6100000', NULL);
                """
            )
        elif variant == "mbtiles":
            conn.executescript(
                """
                CREATE TABLE metadata (name TEXT, value TEXT);
                INSERT INTO metadata VALUES ('name', 'Preview Plus Sample Tiles'), ('format', 'png');
                CREATE TABLE tiles (
                    zoom_level INTEGER,
                    tile_column INTEGER,
                    tile_row INTEGER,
                    tile_data BLOB
                );
                """
            )
            conn.execute("INSERT INTO tiles VALUES (?, ?, ?, ?)", (0, 0, 0, sqlite3.Binary(png_bytes)))
            conn.execute("INSERT INTO tiles VALUES (?, ?, ?, ?)", (1, 0, 1, None))
        else:
            conn.executescript(
                """
                CREATE TABLE extensions (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    bundle_id TEXT NOT NULL,
                    title TEXT NOT NULL,
                    avg_ms REAL,
                    icon_blob BLOB,
                    notes TEXT
                );
                INSERT INTO extensions (bundle_id, title, avg_ms, icon_blob, notes) VALUES
                    ('app.previewplus.archive', 'ArchiveFolderQuickLook', 11.5, X'CAFEBABE', 'libarchive'),
                    ('app.previewplus.markdown', 'MarkdownQuickLook', 24.75, X'89504E47', 'WKWebView'),
                    ('app.previewplus.code', 'CodeQuickLook', 8.2, NULL, 'NSTextView'),
                    ('app.previewplus.data', 'DataQuickLook', 12.9, X'DEADBEEF', NULL);

                CREATE TABLE sample_metrics (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    extension_id INTEGER NOT NULL,
                    sample_count INTEGER NOT NULL,
                    verified INTEGER NOT NULL
                );
                INSERT INTO sample_metrics (extension_id, sample_count, verified) VALUES
                    (1, 45, 1),
                    (2, 12, 1),
                    (3, 143, 1),
                    (4, 28, 1);

                CREATE VIEW extension_summary AS
                SELECT e.title, e.avg_ms, m.sample_count
                FROM extensions e
                JOIN sample_metrics m ON m.extension_id = e.id;
                """
            )
        conn.commit()
    finally:
        conn.close()


def make_provisioning_profile(platform: str, cert_path: Path, key_path: Path) -> bytes:
    now = datetime.datetime(2026, 12, 2, 12, 0, 0)
    expires = datetime.datetime(2027, 12, 2, 12, 0, 0)
    plist_obj = {
        "AppIDName": "Preview Plus Sample",
        "ApplicationIdentifierPrefix": ["2382TFX72P"],
        "CreationDate": now,
        "DeveloperCertificates": [cert_path.read_bytes()],
        "Entitlements": {
            "application-identifier": "2382TFX72P.app.previewplus",
            "com.apple.developer.team-identifier": "2382TFX72P",
            "com.apple.security.app-sandbox": True,
        },
        "ExpirationDate": expires,
        "Name": f"Preview Plus {platform} Development",
        "Platform": [platform],
        "ProvisionedDevices": ["00008132-000000000000001E"],
        "TeamIdentifier": ["2382TFX72P"],
        "TeamName": "Preview Plus Team",
        "TimeToLive": 365,
        "UUID": str(uuid.uuid5(uuid.NAMESPACE_DNS, f"previewplus.{platform}")).upper(),
        "Version": 1,
    }
    xml_plist = plistlib.dumps(plist_obj, fmt=plistlib.FMT_XML)
    with tempfile.TemporaryDirectory() as td:
        td_path = Path(td)
        in_plist = td_path / "profile.plist"
        out_cms = td_path / "profile.cms"
        in_plist.write_bytes(xml_plist)
        subprocess.run(
            [
                "/usr/bin/openssl",
                "cms",
                "-sign",
                "-nodetach",
                "-binary",
                "-in",
                str(in_plist),
                "-out",
                str(out_cms),
                "-outform",
                "DER",
                "-signer",
                str(cert_path),
                "-inkey",
                str(key_path),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        return out_cms.read_bytes()


def generate_data(png_bytes: bytes) -> None:
    base = OUT_DIR / "04_Data"
    base.mkdir(parents=True, exist_ok=True)

    # JSON family (8)
    write_text(
        base / "sample.json",
        json.dumps(
            {
                "app": "Preview Plus",
                "version": "0.0.3",
                "enabled": True,
                "nullable": None,
                "limits": {"maxTextBytes": 2097152, "maxSQLiteRows": 500},
                "extensions": ["ArchiveFolderQuickLook", "MarkdownQuickLook", "CodeQuickLook", "DataQuickLook"],
            },
            indent=2,
        )
        + "\n",
    )

    write_text(
        base / "sample.jsonc",
        """{
  // JSON with Comments (JSONC)
  "name": "preview-plus-workspace",
  "homepage": "https://example.com/preview-plus",
  /* Multi-line block comment
     preserved outside strings */
  "features": [
    "comments",
    "trailing-commas", // trailing comma below
  ],
  "active": true,
}
""",
    )

    # Note: StructuredDataNode strips comments and trailing commas before JSONSerialization,
    # so double-quoted keys/strings ensure clean tree view parsing.
    write_text(
        base / "sample.json5",
        """{
  // JSON5-style configuration with comments and trailing commas
  "format": "json5",
  "settings": {
    "expandDepth": 2,
    "showSizes": true,
  },
  "tags": [
    "structured",
    "tree",
  ],
}
""",
    )

    write_text(
        base / "sample.geojson",
        json.dumps(
            {
                "type": "FeatureCollection",
                "features": [
                    {
                        "type": "Feature",
                        "properties": {"name": "Seoul City Hall", "category": "landmark"},
                        "geometry": {"type": "Point", "coordinates": [126.9780, 37.5665]},
                    }
                ],
            },
            indent=2,
        )
        + "\n",
    )

    write_text(
        base / "sample.har",
        json.dumps(
            {
                "log": {
                    "version": "1.2",
                    "creator": {"name": "Preview Plus", "version": "0.0.3"},
                    "entries": [
                        {
                            "startedDateTime": "2026-12-02T09:00:00.000Z",
                            "time": 42,
                            "request": {"method": "GET", "url": "https://example.com/api/health"},
                            "response": {"status": 200, "statusText": "OK"},
                        }
                    ],
                }
            },
            indent=2,
        )
        + "\n",
    )

    write_text(
        base / "sample.topojson",
        json.dumps(
            {
                "type": "Topology",
                "objects": {
                    "regions": {
                        "type": "GeometryCollection",
                        "geometries": [{"type": "Polygon", "arcs": [[0]], "properties": {"id": "KR-11"}}],
                    }
                },
                "arcs": [[[0, 0], [100, 0], [0, 100], [-100, -100]]],
            },
            indent=2,
        )
        + "\n",
    )

    write_text(
        base / "sample.avsc",
        json.dumps(
            {
                "type": "record",
                "name": "PreviewEvent",
                "namespace": "app.previewplus.events",
                "fields": [
                    {"name": "id", "type": "string"},
                    {"name": "extension", "type": "string"},
                    {"name": "durationMs", "type": "double"},
                ],
            },
            indent=2,
        )
        + "\n",
    )

    write_text(
        base / "Package.resolved",
        json.dumps(
            {
                "pins": [
                    {
                        "identity": "swift-markdown",
                        "kind": "remoteSourceControl",
                        "location": "https://github.com/swiftlang/swift-markdown.git",
                        "state": {"revision": "e7f48b2000000000000000000000000000000000", "version": "0.5.0"},
                    }
                ],
                "version": 2,
            },
            indent=2,
        )
        + "\n",
    )

    # JSON Lines (2)
    write_text(
        base / "sample.jsonl",
        '\n'.join([
            json.dumps({"id": 1, "event": "open", "ext": "swift", "ms": 8.4}),
            json.dumps({"id": 2, "event": "render", "ext": "md", "ms": 22.1}),
            json.dumps({"id": 3, "event": "close", "ext": "zip", "ms": 3.2}),
        ])
        + "\n",
    )
    write_text(
        base / "sample.ndjson",
        '\n'.join([
            json.dumps({"ts": "2026-12-02T09:00:00Z", "level": "INFO", "msg": "Ready"}),
            json.dumps({"ts": "2026-12-02T09:00:01Z", "level": "DEBUG", "msg": "Loaded 4 extensions"}),
        ])
        + "\n",
    )

    # Property Lists (3)
    plist_payload = {
        "CFBundleName": "Preview Plus",
        "CFBundleShortVersionString": "0.0.3",
        "BuildNumber": 3,
        "AverageLatencyMs": 12.75,
        "SandboxEnabled": True,
        "LastChecked": datetime.datetime(2026, 12, 2, 9, 0, 0),
        "SampleBlob": b"\xca\xfe\xba\xbe\x00\x01\x02\x03",
        "SupportedGroups": ["ArchiveFolder", "Markdown", "Code", "Data"],
    }
    write_bytes(base / "sample-xml.plist", plistlib.dumps(plist_payload, fmt=plistlib.FMT_XML))
    write_bytes(base / "sample-binary.plist", plistlib.dumps(plist_payload, fmt=plistlib.FMT_BINARY))

    stringsdict_payload = {
        "%lld files": {
            "NSStringLocalizedFormatKey": "%#@files@",
            "files": {
                "NSStringFormatSpecTypeKey": "NSStringPluralRuleType",
                "NSStringFormatValueTypeKey": "lld",
                "one": "%lld file",
                "other": "%lld files",
            },
        }
    }
    write_bytes(base / "Localizable.stringsdict", plistlib.dumps(stringsdict_payload, fmt=plistlib.FMT_XML))

    # Delimited Tables (4)
    write_text(
        base / "sample.tsv",
        'ID\tExtension\tHandler\tNotes\n'
        '1\t.tsv\tDataQuickLook\tTab-separated table\n'
        '2\t.md\tMarkdownQuickLook\t"Quoted\tvalue"\n'
        '3\t.swift\tCodeQuickLook\t"Says ""Hello"""\n',
    )
    write_text(
        base / "sample.tab",
        "Code\tRegion\tActive\nKR\tSeoul\ttrue\nUS\tCupertino\ttrue\n",
    )
    write_text(
        base / "sample.psv",
        "id|format|delimiter|status\n"
        "1|psv|pipe|ready\n"
        "2|tsv|tab|ready\n"
        "3|dsv|auto|ready\n",
    )
    write_text(
        base / "sample.dsv",
        'id;name;note\n'
        '1;"Preview|Plus";Semicolon delimited\n'
        '2;DataQuickLook;Auto-detected delimiter\n',
    )

    # SQLite Databases (9)
    sqlite_exts = [
        ("sample.sqlite", "generic"),
        ("sample.sqlite3", "generic"),
        ("sample.db", "generic"),
        ("sample.db3", "generic"),
        ("sample.gpkg", "gpkg"),
        ("sample.mbtiles", "mbtiles"),
        ("sample.sqlitedb", "generic"),
        ("sample.s3db", "generic"),
        ("sample.sl3", "generic"),
    ]
    for fname, variant in sqlite_exts:
        make_sqlite_db(base / fname, variant, png_bytes)

    # Provisioning Profiles (2) — real CMS DER signed XML plists
    with tempfile.TemporaryDirectory() as td:
        td_path = Path(td)
        cert_path = td_path / "cert.pem"
        key_path = td_path / "key.pem"
        subprocess.run(
            [
                "/usr/bin/openssl",
                "req",
                "-x509",
                "-newkey",
                "rsa:2048",
                "-nodes",
                "-keyout",
                str(key_path),
                "-out",
                str(cert_path),
                "-subj",
                "/CN=Preview Plus Sample",
                "-days",
                "365",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        write_bytes(base / "sample.mobileprovision", make_provisioning_profile("iOS", cert_path, key_path))
        write_bytes(base / "sample.provisionprofile", make_provisioning_profile("OSX", cert_path, key_path))


# ---------------------------------------------------------------------------
# 5. Edge Cases (10 items)
# ---------------------------------------------------------------------------


def generate_edge_cases(png_bytes: bytes) -> None:
    base = OUT_DIR / "05_EdgeCases"
    base.mkdir(parents=True, exist_ok=True)

    # 1. MPEG-2 Transport Stream (.ts) — 5 x 188-byte packets starting with 0x47
    mpeg_pkt = bytearray([0x47, 0x40, 0x00, 0x10]) + bytearray(184)
    write_bytes(base / "mpeg-stream.ts", bytes(mpeg_pkt) * 5)

    # 2. AVCHD Transport Stream (.mts) — 5 x 192-byte packets with 0x47 at byte offset 4
    avchd_pkt = bytearray([0x00, 0x00, 0x00, 0x01, 0x47, 0x40, 0x00, 0x10]) + bytearray(184)
    write_bytes(base / "avchd-stream.mts", bytes(avchd_pkt) * 5)

    # 3. UTF-8 BOM JSON
    bom_json = b"\xef\xbb\xbf" + json.dumps({"bom": "UTF-8", "supported": True}, indent=2).encode("utf-8") + b"\n"
    write_bytes(base / "utf8-bom.json", bom_json)

    # 4. UTF-16 LE BOM Swift source
    swift_src = "// UTF-16 LE BOM Swift file\nlet greeting = \"안녕하세요 Preview Plus\"\nprint(greeting)\n"
    write_bytes(base / "utf16-le-code.swift", b"\xff\xfe" + swift_src.encode("utf-16-le"))

    # 5. Korean Unicode filenames inside ZIP
    write_bytes(
        base / "korean-unicode.zip",
        make_zip_bytes([
            ("문서/안내.md", "# 한글 파일명 테스트\n\n유니코드 경로 정상 표시 확인.\n".encode("utf-8")),
            ("소스/메인.swift", "let message = \"한글 경로 테스트\"\n".encode("utf-8")),
        ]),
    )

    # 6. CSV, HTML, SVG, TXT intentionally NOT overridden (uses macOS built-in Quick Look)
    write_text(
        base / "not-overridden.csv",
        "id,name,owner\n1,sample.csv,macOS Built-in Quick Look\n2,sample.tsv,Preview Plus\n",
    )
    write_text(
        base / "not-overridden.html",
        "<!DOCTYPE html>\n<html lang=\"en\">\n<head><meta charset=\"utf-8\"><title>Native HTML Preview</title></head>\n"
        "<body><h1>macOS Built-in HTML Preview</h1><p>Preview Plus leaves .html/.htm to macOS Quick Look.</p></body>\n</html>\n",
    )
    write_text(
        base / "not-overridden.svg",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"180\" height=\"64\" viewBox=\"0 0 180 64\">\n"
        "  <rect x=\"2\" y=\"2\" width=\"176\" height=\"60\" rx=\"12\" fill=\"#0f172a\" stroke=\"#38bdf8\" stroke-width=\"2\" />\n"
        "  <text x=\"90\" y=\"38\" text-anchor=\"middle\" fill=\"#f8fafc\" font-family=\"sans-serif\" font-size=\"13\">Native SVG Preview</text>\n"
        "</svg>\n",
    )
    write_text(
        base / "not-overridden.txt",
        "macOS Built-in Plain Text Preview (.txt)\n\n"
        "macOS reserves public.plain-text for the system QLPreviewGenerationExtension.\n",
    )

    # 7. Markdown with relative local image (InlineLocalAssets)
    md_img_dir = base / "MarkdownWithLocalImage"
    write_bytes(md_img_dir / "sample-diagram.png", png_bytes)
    write_text(
        md_img_dir / "doc-with-local-image.md",
        "# Local Image Inlining Test\n\n"
        "Relative image below should render via `InlineLocalAssets`:\n\n"
        "![Sample Diagram](sample-diagram.png)\n",
    )

    # 8. EmptyFolder
    (base / "EmptyFolder").mkdir(parents=True, exist_ok=True)


# ---------------------------------------------------------------------------
# 6. TestFiles/README.md
# ---------------------------------------------------------------------------


def generate_readme() -> None:
    content = """# Preview Plus Test Files

`python3 scripts/generate-test-files.py`로 생성된 Quick Look 확장별 테스트 파일 모음입니다.

## 폴더 구성

| 폴더 | 대상 확장 | 항목 수 | 설명 |
| :--- | :--- | ---: | :--- |
| `01_ArchiveFolder/` | `ArchiveFolderQuickLook` | 45 | `SampleFolder/` + ZIP 계열(12), TAR 계열(13), 단일 압축(8), 기타 아카이브/패키지(11) |
| `02_Markdown/` | `MarkdownQuickLook` | 12 | Markdown 9종(`.md`~`.mdx`), Mermaid 2종(`.mmd`, `.mermaid`), Jupyter Notebook(`.ipynb`) |
| `03_Code/` | `CodeQuickLook` | 121 | 언어(50), 웹/마크업(18), 설정/빌드(25), 셰이더/DSL(13), 문서/HTTP/자막(13), 특수 파일명(2) |
| `04_Data/` | `DataQuickLook` | 28 | JSON 계열(8), JSONL/NDJSON(2), Plist/Stringsdict(3), 구분자 표(4), SQLite(9), 프로파일(2) |
| `05_EdgeCases/` | 공통 예외/경계 케이스 | 11 | 아래 경계 케이스 표 참고 |

## Finder에서 테스트하는 방법

1. **Preview Plus.app**을 한 번 실행하고 `시스템 설정 → 로그인 항목 및 확장 프로그램 → Quick Look`에서 4개 확장이 모두 활성화되어 있는지 확인합니다.
2. Finder에서 원하는 폴더로 이동한 뒤 파일을 선택하고 **Spacebar**를 누른 상태에서 **위/아래 방향키**로 이동하며 미리보기를 확인합니다.
3. Xcode가 설치된 Mac에서는 Xcode 내장 `ProvisoningProfileQuicklookExtension`이 `.mobileprovision`/`.provisionprofile` 미리보기 우선권을 가집니다. Preview Plus UI로 테스트하려면 시스템 설정 Quick Look에서 Xcode 확장을 끄면 `DataQuickLook`으로 표시됩니다(테스트 파일은 실제 CMS 서명되어 있어 양쪽 모두 정상 동작합니다).

## `05_EdgeCases/` 기대 동작

| 파일/폴더 | 기대 동작 |
| :--- | :--- |
| `mpeg-stream.ts`, `avchd-stream.mts` | MPEG/AVCHD Transport Stream 바이너리로 의도적으로 생성되어 `CodeQuickLook`이 처리를 거부함 (`03_Code/WebAndMarkup/sample.ts`, `sample.mts`는 TypeScript 코드로 정상 표시) |
| `utf8-bom.json` | UTF-8 BOM(`EF BB BF`)이 제거되어 `DataQuickLook` 트리 뷰로 정상 파싱됨 |
| `utf16-le-code.swift` | UTF-16 LE BOM(`FF FE`) 파일이 바이너리로 오인되지 않고 `CodeQuickLook`에서 정상 디코딩됨 |
| `korean-unicode.zip` | 한글 폴더/파일명(`문서/안내.md`, `소스/메인.swift`)이 깨지지 않고 표시됨 |
| `not-overridden.csv`, `not-overridden.html`, `not-overridden.svg`, `not-overridden.txt` | Preview Plus가 가로채지 않아 macOS 기본 Quick Look으로 표시됨 |
| `MarkdownWithLocalImage/` | `doc-with-local-image.md` 내 상대 경로 `sample-diagram.png`가 인라인 이미지로 표시됨 |
| `EmptyFolder/` | 빈 폴더 상태가 오류 없이 표시됨 |

## 재생성

```bash
python3 scripts/generate-test-files.py
```
"""
    write_text(OUT_DIR / "README.md", content)


def main() -> None:
    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    png_bytes = make_png()
    generate_archive_folder(png_bytes)
    generate_markdown(png_bytes)
    generate_code()
    generate_data(png_bytes)
    generate_edge_cases(png_bytes)
    generate_readme()

    total_files = sum(1 for p in OUT_DIR.rglob("*") if p.is_file())
    total_dirs = sum(1 for p in OUT_DIR.rglob("*") if p.is_dir())
    print(f"Generated {total_files} files across {total_dirs} directories in {OUT_DIR}")


if __name__ == "__main__":
    main()
