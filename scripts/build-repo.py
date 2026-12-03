#!/usr/bin/env python3
"""Build a flat Cydia APT repository from the locally built package."""

import bz2
import datetime
import email.utils
import gzip
import hashlib
import html
import pathlib
import shutil
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
PACKAGES = [
    ROOT / "build/com.legacydrop.app_0.1.0_iphoneos-arm.deb",
    ROOT / "build/com.legacydrop.share_0.1.0_iphoneos-arm.deb",
]
DEST = ROOT / "build/cydia-repo"


def digest(path: pathlib.Path, algorithm: str) -> str:
    value = hashlib.new(algorithm)
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()


def main() -> None:
    if not PACKAGES[0].is_file():
        raise SystemExit("Construisez d'abord l'application avec ./scripts/build-ios.sh")
    DEST.mkdir(parents=True, exist_ok=True)
    (DEST / "debs").mkdir(exist_ok=True)
    (DEST / ".nojekyll").touch()
    stanzas = []
    available = [package for package in PACKAGES if package.is_file()]
    for package in available:
        packaged = DEST / "debs" / package.name
        shutil.copy2(package, packaged)
        control = subprocess.check_output(["dpkg-deb", "--field", str(package)], text=True).rstrip()
        stanzas.append(
            control + "\n"
            + f"Filename: debs/{package.name}\n"
            + f"Size: {packaged.stat().st_size}\n"
            + f"MD5sum: {digest(packaged, 'md5')}\n"
            + f"SHA256: {digest(packaged, 'sha256')}\n\n"
        )
    stanza = "".join(stanzas)
    (DEST / "Packages").write_text(stanza, encoding="utf-8")
    with gzip.GzipFile(filename="", mode="wb", fileobj=(DEST / "Packages.gz").open("wb"), mtime=0) as out:
        out.write(stanza.encode())
    (DEST / "Packages.bz2").write_bytes(bz2.compress(stanza.encode()))
    indexed = [DEST / name for name in ("Packages", "Packages.gz", "Packages.bz2")]
    release = [
        "Origin: LegacyDrop",
        "Label: LegacyDrop",
        "Suite: stable",
        "Codename: legacydrop",
        "Version: 0.1.0",
        "Architectures: iphoneos-arm",
        "Components: main",
        "Description: Transfert local pour anciens appareils iOS",
        "Date: " + email.utils.format_datetime(datetime.datetime.now(datetime.timezone.utc)),
        "MD5Sum:",
    ]
    release += [f" {digest(path, 'md5')} {path.stat().st_size} {path.name}" for path in indexed]
    release += ["SHA256:"]
    release += [f" {digest(path, 'sha256')} {path.stat().st_size} {path.name}" for path in indexed]
    (DEST / "Release").write_text("\n".join(release) + "\n", encoding="utf-8")
    (DEST / "index.html").write_text(
        "<!doctype html><html lang=fr><meta charset=utf-8><title>LegacyDrop Cydia</title>"
        "<h1>LegacyDrop — préversion expérimentale</h1>"
        "<p>Un transfert de fichier texte entre iPhone 4S et Mac a été vérifié. Le tweak Photos et les autres types de fichiers attendent des tests. "
        "Consultez les résultats des tests avant l'installation.</p>"
        '<p><a href="https://github.com/rb7jx9kh85-prog/LegacyDrop/blob/main/docs/FEASIBILITY.md">État des tests</a></p>'
        + "".join(f'<p><a href="debs/{html.escape(package.name)}">{html.escape(package.name)}</a></p>' for package in available)
        + "</html>\n",
        encoding="utf-8",
    )
    print(f"Dépôt local prêt : {DEST}")


if __name__ == "__main__":
    main()
