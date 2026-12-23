#!/usr/bin/env python3
"""Generate categorized RELEASE_NOTES.md from git history and CHANGELOG.md.

Usage:
    python3 scripts/generate_release_notes.py [--version v1.2.0] [--output RELEASE_NOTES.md]
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from collections import OrderedDict
from pathlib import Path

CATEGORY_ORDER = [
    "✨ New Features",
    "🎨 UI & Design",
    "🔌 Sources & Scrapers",
    "🐛 Fixes & Improvements",
]

_UI_KEYWORDS = re.compile(
    r"\b(ui|ux|design|theme|icon|logo|launcher|layout|kotatsu|grid|dialog|changelog|banner|what'?s new|monochrome)\b",
    re.IGNORECASE,
)
_SOURCE_KEYWORDS = re.compile(
    r"\b(source|sources|scraper|provider|qidian|mangadex|anilist|asura|asurascans|rss|atom|wordpress|next\.js|nextjs|smartweb|translat\w*|catalog)\b",
    re.IGNORECASE,
)
_FEAT_KEYWORDS = re.compile(
    r"^(feat(\([^)]*\))?:|\s*(add|added|implement|introduce|overhaul|upgrade|support)\b)",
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
    head_commit = _run_git(["rev-parse", "HEAD"], repo_root)
    for tag in tags:
        if tag == current_tag:
            continue
        tag_commit = _run_git(["rev-list", "-n", "1", tag], repo_root)
        # Skip tags pointing directly at HEAD so we compare against the prior release.
        if head_commit and tag_commit == head_commit:
            continue
        # Only consider tags strictly reachable as ancestors of HEAD.
        anc = subprocess.run(
            ["git", "merge-base", "--is-ancestor", tag, "HEAD"],
            cwd=repo_root,
            check=False,
            capture_output=True,
        )
        if anc.returncode == 0:
            return tag
    return None


def classify_commit(subject: str) -> str:
    clean = subject.strip()
    if re.match(r"^(fix|bug|hotfix|ci|build|chore|refactor|perf|test|docs)(\([^)]*\))?:", clean, re.IGNORECASE):
        if _UI_KEYWORDS.search(clean):
            return "🎨 UI & Design"
        if _SOURCE_KEYWORDS.search(clean):
            return "🔌 Sources & Scrapers"
        return "🐛 Fixes & Improvements"
    if re.match(r"^feat(\([^)]*\))?:", clean, re.IGNORECASE):
        if _UI_KEYWORDS.search(clean) and not re.search(r"\b(translation|sqlite|changelog|release notes|signing)\b", clean, re.IGNORECASE):
            return "🎨 UI & Design"
        if _SOURCE_KEYWORDS.search(clean) and not re.search(r"\b(ui|theme|logo|icon|signing|ci)\b", clean, re.IGNORECASE):
            return "🔌 Sources & Scrapers"
        return "✨ New Features"
    if _UI_KEYWORDS.search(clean):
        return "🎨 UI & Design"
    if _SOURCE_KEYWORDS.search(clean):
        return "🔌 Sources & Scrapers"
    if _FEAT_KEYWORDS.search(clean):
        return "✨ New Features"
    return "🐛 Fixes & Improvements"


def parse_changelog_section(changelog_text: str, version: str) -> OrderedDict[str, list[str]]:
    """Extract categorized bullet lines for [version] from CHANGELOG.md."""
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
            heading = line[4:].strip()
            matched = next((c for c in CATEGORY_ORDER if c.lower() == heading.lower() or heading.lower() in c.lower()), None)
            if matched is None:
                if "feature" in heading.lower():
                    matched = "✨ New Features"
                elif "ui" in heading.lower() or "design" in heading.lower():
                    matched = "🎨 UI & Design"
                elif "source" in heading.lower() or "scraper" in heading.lower():
                    matched = "🔌 Sources & Scrapers"
                else:
                    matched = "🐛 Fixes & Improvements"
            current_cat = matched
        elif line.startswith("- ") or line.startswith("* "):
            bullet = line[2:].strip()
            if bullet:
                categories[current_cat].append(bullet)

    return OrderedDict((k, v) for k, v in categories.items() if v)


def _normalize_for_dedup(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", text.lower()).strip()


def collect_commit_lines(prev_tag: str | None, repo_root: Path) -> list[str]:
    rev_range = f"{prev_tag}..HEAD" if prev_tag else "HEAD"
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
        # Avoid echoing raw commit summary if curated changelog already covers the version thoroughly.
        if curated and any(
            norm in existing or existing in norm
            for existing in seen_norms
            if len(existing) >= 12
        ):
            continue
        cat = classify_commit(subject)
        merged[cat].append(subject)
        seen_norms.add(norm)

    lines: list[str] = [f"## Universal Release Tracker {version}"]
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
        lines.append("### 🐛 Fixes & Improvements")
        lines.append("- Maintenance release and platform build refresh.")

    lines.append("")
    lines.append("---")
    lines.append("")
    lines.append("### 📦 Downloads")
    lines.append("- **Android:** `universal-release-tracker-android.apk` (permanently signed)")
    lines.append("- **Linux (x64):** `universal-release-tracker-linux-x64.tar.gz`")
    lines.append("- **Windows (x64):** `universal-release-tracker-windows-x64.zip`")
    lines.append("- **macOS (Universal):** `universal-release-tracker-macos-universal.zip`")
    lines.append("- **iOS (Unsigned IPA):** `universal-release-tracker-ios-unsigned.ipa`")
    lines.append("")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate RELEASE_NOTES.md")
    parser.add_argument("--version", default=None, help="Release tag/version (e.g. v1.2.0)")
    parser.add_argument("--output", default="RELEASE_NOTES.md", help="Output markdown path")
    parser.add_argument("--changelog", default="CHANGELOG.md", help="Input CHANGELOG.md path")
    parser.add_argument("--repo-root", default=".", help="Git repository root")
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    version = resolve_version(args.version, repo_root)
    prev_tag = find_previous_tag(version, repo_root)

    changelog_path = Path(args.changelog)
    if not changelog_path.is_absolute():
        changelog_path = repo_root / changelog_path
    changelog_text = changelog_path.read_text(encoding="utf-8") if changelog_path.is_file() else ""

    commits = collect_commit_lines(prev_tag, repo_root)
    notes = build_release_notes(version, prev_tag, changelog_text, commits)

    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = repo_root / out_path
    out_path.write_text(notes, encoding="utf-8")
    print(f"Wrote {out_path} for {version} (prev_tag={prev_tag or 'none'}, commits={len(commits)})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
