#!/usr/bin/env python3
"""Generate categorized RELEASE_NOTES.md from git history and CHANGELOG.md.

Categories:
  - 🎨 Branding & Animation
  - ✨ New Features
  - 🐛 Bug Fixes
  - 📚 Documentation & Repository
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import re
import subprocess
import sys
from collections import OrderedDict
from pathlib import Path

CATEGORY_ORDER = [
    "🎨 Branding & Animation",
    "✨ New Features",
    "🐛 Bug Fixes",
    "📚 Documentation & Repository",
]

_BRANDING_KEYWORDS = re.compile(
    r"\b(brand|rebrand|yomitsu|mascot|fox|logo|icon|launcher|animation|launch|splash|storyboard|ui|ux|design|theme|banner|halftone|grid|kotatsu)\b",
    re.IGNORECASE,
)
_DOCS_KEYWORDS = re.compile(
    r"\b(readme|doc|docs|documentation|changelog|screenshot|screenshots|release notes|repository|repo|topics|guide)\b",
    re.IGNORECASE,
)
_BUG_KEYWORDS = re.compile(
    r"^(fix|bug|hotfix|harden|guard)(\([^)]*\))?:|\b(fix|fixed|crash|corrupt|retry|hardening|lintvital|resilience|fallback|timeout|error)\b",
    re.IGNORECASE,
)


def _run_git(args: list[str], cwd: Path) -> str:
    result = subprocess.run(
        ["git", *args],
        cwd=cwd,
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


def resolve_version(explicit: str | None, repo_root: Path) -> str:
    if explicit and explicit.strip():
        v = explicit.strip()
        return v if v.startswith("v") else f"v{v}"

    ref_name = os.environ.get("GITHUB_REF_NAME", "").strip()
    if ref_name.startswith("v"):
        return ref_name

    exact_tag = _run_git(["describe", "--tags", "--exact-match", "HEAD"], repo_root)
    if exact_tag:
        return exact_tag if exact_tag.startswith("v") else f"v{exact_tag}"

    pubspec = repo_root / "pubspec.yaml"
    if pubspec.is_file():
        m = re.search(
            r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+[^\s+]*)",
            pubspec.read_text(encoding="utf-8"),
            re.MULTILINE,
        )
        if m:
            return f"v{m.group(1)}"

    return "v0.0.0"


def find_previous_tag(current_tag: str, repo_root: Path) -> str | None:
    raw = _run_git(["tag", "--list", "v*", "--sort=-v:refname"], repo_root)
    if not raw:
        return None
    tags = [t.strip() for t in raw.splitlines() if t.strip()]
    # Anchor at current_tag if it already exists (supports clean backfills!), otherwise HEAD.
    target_rev = current_tag if current_tag in tags else "HEAD"
    target_commit = _run_git(["rev-list", "-n", "1", target_rev], repo_root)
    for tag in tags:
        if tag == current_tag:
            continue
        tag_commit = _run_git(["rev-list", "-n", "1", tag], repo_root)
        if target_commit and tag_commit == target_commit:
            continue
        anc = subprocess.run(
            ["git", "merge-base", "--is-ancestor", tag, target_rev],
            cwd=repo_root,
            check=False,
            capture_output=True,
        )
        if anc.returncode == 0:
            return tag
    return None


def classify_commit(subject: str) -> str:
    clean = subject.strip()
    if _BUG_KEYWORDS.search(clean):
        return "🐛 Bug Fixes"
    if _DOCS_KEYWORDS.search(clean) and not clean.lower().startswith("feat"):
        return "📚 Documentation & Repository"
    if _BRANDING_KEYWORDS.search(clean):
        return "🎨 Branding & Animation"
    return "✨ New Features"


def _map_heading(heading: str) -> str:
    h = heading.lower()
    if "brand" in h or "animation" in h or "ui" in h or "design" in h:
        return "🎨 Branding & Animation"
    if "doc" in h or "repository" in h or "readme" in h:
        return "📚 Documentation & Repository"
    if "fix" in h or "bug" in h or "improv" in h:
        return "🐛 Bug Fixes"
    return "✨ New Features"


def parse_changelog_section(changelog_text: str, version: str) -> OrderedDict[str, list[str]]:
    bare = version.lstrip("vV")
    pattern = re.compile(rf"^##\s+v?{re.escape(bare)}\b.*$", re.MULTILINE)
    match = pattern.search(changelog_text)
    if not match:
        return OrderedDict()

    start = match.end()
    next_heading = re.search(r"^##\s+", changelog_text[start:], re.MULTILINE)
    section = changelog_text[start : start + next_heading.start()] if next_heading else changelog_text[start:]

    categories: OrderedDict[str, list[str]] = OrderedDict(
        (cat, []) for cat in CATEGORY_ORDER
    )
    current_cat = "✨ New Features"
    for raw_line in section.splitlines():
        line = raw_line.strip()
        if line.startswith("### "):
            current_cat = _map_heading(line[4:].strip())
        elif line.startswith("- ") or line.startswith("* "):
            bullet = line[2:].strip()
            if bullet:
                categories[current_cat].append(bullet)

    return OrderedDict((k, v) for k, v in categories.items() if v)


def _normalize_for_dedup(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", text.lower()).strip()


def collect_commit_lines(prev_tag: str | None, current_tag: str, repo_root: Path) -> list[str]:
    tags_raw = _run_git(["tag", "--list", current_tag], repo_root)
    end_ref = current_tag if tags_raw.strip() == current_tag else "HEAD"
    rev_range = f"{prev_tag}..{end_ref}" if prev_tag else end_ref
    raw = _run_git(["log", "--no-merges", "--pretty=format:%s", rev_range], repo_root)
    if not raw:
        return []
    return [line.strip() for line in raw.splitlines() if line.strip()]


def build_release_notes(
    version: str,
    prev_tag: str | None,
    changelog_text: str,
    commits: list[str],
) -> str:
    merged: OrderedDict[str, list[str]] = OrderedDict(
        (cat, []) for cat in CATEGORY_ORDER
    )
    seen_norms: set[str] = set()

    curated = parse_changelog_section(changelog_text, version)
    for cat, items in curated.items():
        for item in items:
            merged[cat].append(item)
            seen_norms.add(_normalize_for_dedup(item))

    for subject in commits:
        stripped = re.sub(r"^[a-z]+(\([^)]*\))?:\s*", "", subject, flags=re.IGNORECASE).strip()
        norm = _normalize_for_dedup(stripped)
        if not norm or norm in seen_norms:
            continue
        if curated and any(
            norm in existing or existing in norm
            for existing in seen_norms
            if len(existing) >= 12
        ):
            continue
        # Skip redundant single-line release title commits when curated CHANGELOG covers this version.
        if curated and re.search(rf"\b{re.escape(version)}\b", subject, re.IGNORECASE):
            continue
        cat = classify_commit(subject)
        merged[cat].append(subject)
        seen_norms.add(norm)

    lines: list[str] = [f"## YoMiTsu (ヨミツ) {version} — *Read • Watch • Track*"]
    if prev_tag:
        lines.append("")
        lines.append(f"_Changes since `{prev_tag}`_")

    has_items = False
    for cat in CATEGORY_ORDER:
        items = merged[cat]
        if not items:
            continue
        has_items = True
        lines.append("")
        lines.append(f"### {cat}")
        for item in items:
            lines.append(f"- {item}")

    if not has_items:
        lines.append("")
        lines.append("### 🐛 Bug Fixes")
        lines.append("- Maintenance release and multi-platform build refresh.")

    lines.append("")
    lines.append("---")
    lines.append("")
    lines.append('### 📦 Downloads')
    lines.append('- **Android:** `yomitsu-android.apk` (permanently signed — installs cleanly over previous releases)')
    lines.append('- **Linux (x64):** `yomitsu-linux-x64.tar.gz`')
    lines.append('- **Windows (x64):** `yomitsu-windows-x64.zip`')
    lines.append('- **macOS (Universal DMG):** `yomitsu-macos.dmg` — drag `YoMiTsu.app` into `/Applications`, then run `xattr -cr /Applications/YoMiTsu.app` if Gatekeeper warns')
    lines.append('- **iOS / iPadOS (AltStore / SideStore / Sideloadly / TrollStore):** `yomitsu-ios-unsigned.ipa` or add feed `https://raw.githubusercontent.com/OneShadowAK/YoMiTsu/main/altstore-source.json`')
    lines.append("")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate RELEASE_NOTES.md")
    parser.add_argument("--version", default=None, help="Release tag/version (e.g. v1.4.0)")
    parser.add_argument("--output", default="RELEASE_NOTES.md", help="Output markdown path")
    parser.add_argument("--changelog", default="CHANGELOG.md", help="Input CHANGELOG.md path")
    parser.add_argument("--repo-root", default=".", help="Git repository root")
    parser.add_argument(
        "--update-altstore",
        action="store_true",
        help="Also update altstore-source.json with the new version/date/notes",
    )
    parser.add_argument("--ipa-size", type=int, default=0, help="Optional iOS .ipa byte size")
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    version = resolve_version(args.version, repo_root)
    prev_tag = find_previous_tag(version, repo_root)

    changelog_path = Path(args.changelog)
    if not changelog_path.is_absolute():
        changelog_path = repo_root / changelog_path
    changelog_text = changelog_path.read_text(encoding="utf-8") if changelog_path.is_file() else ""

    commits = collect_commit_lines(prev_tag, version, repo_root)
    notes = build_release_notes(version, prev_tag, changelog_text, commits)

    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = repo_root / out_path
    out_path.write_text(notes, encoding="utf-8")
    print(f"Wrote {out_path} for {version} (prev_tag={prev_tag or 'none'}, commits={len(commits)})")

    if args.update_altstore:
        alt_path = repo_root / "altstore-source.json"
        if alt_path.is_file():
            data = json.loads(alt_path.read_text(encoding="utf-8"))
            bare = version.lstrip("vV")
            pubspec = repo_root / "pubspec.yaml"
            build_ver = "9"
            if pubspec.is_file():
                bm = re.search(r"^version:\s*[^\s+]+\+(\d+)", pubspec.read_text(encoding="utf-8"), re.M)
                if bm:
                    build_ver = bm.group(1)
            today = datetime.date.today().isoformat()
            dl_url = f"https://github.com/OneShadowAK/YoMiTsu/releases/download/{version}/yomitsu-ios-unsigned.ipa"
            summary = re.sub(r"[#*_`]+", "", notes).strip()[:320]
            apps = data.get("apps", [])
            if apps:
                versions = apps[0].setdefault("versions", [])
                versions = [v for v in versions if v.get("version") != bare]
                versions.insert(
                    0,
                    {
                        "version": bare,
                        "buildVersion": build_ver,
                        "date": today,
                        "localizedDescription": summary,
                        "downloadURL": dl_url,
                        "size": args.ipa_size,
                        "minOSVersion": "13.0",
                    },
                )
                apps[0]["versions"] = versions[:10]
            alt_path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
            print(f"Updated {alt_path} for {version}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
