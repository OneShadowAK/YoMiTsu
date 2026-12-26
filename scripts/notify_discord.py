#!/usr/bin/env python3
"""Rate-limit-safe Discord webhook notifier for YoMiTsu (commits, release, changelog)."""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO = "YoMitsuApp/YoMiTsu"
REPO_URL = f"https://github.com/{REPO}"
GITHUB_LOGO_URL = (
    "https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/"
    "assets/branding/github_logo.png"
)
APP_ICON_URL = (
    "https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/"
    "assets/app_icon.png"
)
ALTSTORE_URL = (
    "https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/"
    "altstore-source.json"
)
DISCORD_DESC_LIMIT = 3900


def _base_author() -> dict[str, str]:
    return {
        "name": REPO,
        "url": REPO_URL,
        "icon_url": GITHUB_LOGO_URL,
    }


def _post_webhook(webhook_url: str, payload: dict, dry_run: bool, mode: str) -> None:
    if dry_run:
        print(f"[DRY-RUN][{mode}] username={payload.get('username')!r}")
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return
    if not webhook_url or not webhook_url.startswith("https://"):
        print(f"[SKIP][{mode}] Webhook secret is empty or not configured.")
        return

    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        webhook_url,
        data=body,
        headers={
            "Content-Type": "application/json",
            "User-Agent": "YoMiTsu-CI-Notifier/1.0 (+https://github.com/YoMitsuApp/YoMiTsu)",
        },
        method="POST",
    )
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=15) as resp:
                print(f"[SENT][{mode}] HTTP {resp.status}")
                return
        except urllib.error.HTTPError as err:
            if err.code == 429 and attempt < 2:
                retry_after = 2.0
                try:
                    data = json.loads(err.read().decode("utf-8"))
                    retry_after = float(data.get("retry_after", 2.0))
                except Exception:
                    pass
                time.sleep(min(retry_after, 10.0))
                continue
            print(f"[WARN][{mode}] Discord returned HTTP {err.code}: {err.reason}")
            return
        except Exception as exc:
            print(f"[WARN][{mode}] Could not post webhook ({type(exc).__name__}): {exc}")
            return


def _git_recent_commits(limit: int = 5) -> list[dict]:
    try:
        out = subprocess.check_output(
            [
                "git",
                "log",
                f"-n{limit}",
                "--pretty=format:%H%x1f%h%x1f%an%x1f%s",
            ],
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        return []
    commits: list[dict] = []
    for line in out.strip().splitlines():
        parts = line.split("\x1f", 3)
        if len(parts) != 4:
            continue
        full, short, author, subject = parts
        commits.append(
            {
                "id": full,
                "short": short,
                "message": subject,
                "author": {"name": author},
                "url": f"{REPO_URL}/commit/{full}",
            }
        )
    return commits


def build_commits_payload() -> dict:
    event_path = os.environ.get("GITHUB_EVENT_PATH", "")
    commits: list[dict] = []
    compare_url = f"{REPO_URL}/commits/main"
    branch = "main"
    pusher = os.environ.get("GITHUB_ACTOR", "YoMitsuApp")

    if event_path and Path(event_path).is_file():
        try:
            event = json.loads(Path(event_path).read_text(encoding="utf-8"))
            ref = str(event.get("ref", "refs/heads/main"))
            branch = ref.split("/")[-1]
            pusher = (event.get("pusher") or {}).get("name") or pusher
            compare_url = str(event.get("compare") or compare_url)
            for c in event.get("commits") or []:
                cid = str(c.get("id", ""))
                commits.append(
                    {
                        "id": cid,
                        "short": cid[:7],
                        "message": str(c.get("message", "")).splitlines()[0],
                        "author": {"name": (c.get("author") or {}).get("name", pusher)},
                        "url": str(c.get("url") or f"{REPO_URL}/commit/{cid}"),
                    }
                )
        except Exception:
            pass

    if not commits:
        commits = _git_recent_commits(5)

    lines: list[str] = []
    for c in commits[:15]:
        sha = c.get("short") or str(c.get("id", ""))[:7]
        url = c.get("url") or f"{REPO_URL}/commit/{c.get('id', sha)}"
        msg = str(c.get("message", "")).replace("\n", " ").strip()
        if len(msg) > 120:
            msg = msg[:117] + "..."
        author = (c.get("author") or {}).get("name", pusher)
        lines.append(f"[`{sha}`]({url}) {msg} — *{author}*")

    desc = "\n".join(lines) if lines else "No new commits found."
    if len(desc) > DISCORD_DESC_LIMIT:
        desc = desc[: DISCORD_DESC_LIMIT - 20] + "\n…"

    return {
        "username": "GitHub • YoMiTsu Commits",
        "avatar_url": GITHUB_LOGO_URL,
        "embeds": [
            {
                "author": _base_author(),
                "title": f"{len(commits)} new commit(s) pushed to `{branch}`",
                "url": compare_url,
                "description": desc,
                "color": 0x24292F,
                "thumbnail": {"url": APP_ICON_URL},
                "footer": {"text": f"Pushed by {pusher} • YoMiTsu CI"},
            }
        ],
    }


def _fetch_release_info(tag_override: str | None) -> dict | None:
    tag = (tag_override or os.environ.get("RELEASE_TAG") or "").strip()
    args = ["gh", "release", "view"]
    if tag:
        args.append(tag)
    args.extend(["--repo", REPO, "--json", "tagName,name,url,assets,publishedAt"])
    try:
        out = subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=20)
        return json.loads(out)
    except Exception:
        pass

    api_url = (
        f"https://api.github.com/repos/{REPO}/releases/tags/{tag}"
        if tag
        else f"https://api.github.com/repos/{REPO}/releases/latest"
    )
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "YoMiTsu-CI-Notifier/1.0"}
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    try:
        req = urllib.request.Request(api_url, headers=headers)
        with urllib.request.urlopen(req, timeout=20) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
        return {
            "tagName": raw.get("tag_name", tag or "latest"),
            "name": raw.get("name", ""),
            "url": raw.get("html_url", f"{REPO_URL}/releases"),
            "assets": [
                {
                    "name": a.get("name", ""),
                    "size": a.get("size", 0),
                    "url": a.get("browser_download_url", ""),
                }
                for a in raw.get("assets") or []
            ],
        }
    except Exception:
        return None


def _fmt_size(size_bytes: int) -> str:
    if size_bytes <= 0:
        return "size N/A"
    mb = size_bytes / (1024 * 1024)
    if mb >= 1:
        return f"{mb:.1f} MB"
    return f"{size_bytes / 1024:.0f} KB"


def build_release_payload(tag_override: str | None = None) -> dict:
    info = _fetch_release_info(tag_override)
    if info is None:
        tag = tag_override or os.environ.get("RELEASE_TAG") or "latest"
        return {
            "username": "GitHub • YoMiTsu Releases",
            "avatar_url": GITHUB_LOGO_URL,
            "embeds": [
                {
                    "author": _base_author(),
                    "title": f"YoMiTsu {tag} Released!",
                    "url": f"{REPO_URL}/releases",
                    "description": f"View assets & release notes at {REPO_URL}/releases",
                    "color": 0x10B981,
                    "thumbnail": {"url": APP_ICON_URL},
                    "footer": {"text": "YoMiTsu Cross-Platform Release"},
                }
            ],
        }

    tag = info.get("tagName") or "latest"
    rel_url = info.get("url") or f"{REPO_URL}/releases/tag/{tag}"
    assets = info.get("assets") or []
    asset_map = {str(a.get("name", "")): a for a in assets}

    def line(label: str, filename: str, extra: str = "") -> str | None:
        a = asset_map.get(filename)
        if not a:
            return None
        dl = a.get("url") or f"{REPO_URL}/releases/download/{tag}/{filename}"
        sz = _fmt_size(int(a.get("size") or 0))
        return f"• **{label}:** [`{filename}`]({dl}) ({sz}){extra}"

    lines = [
        x
        for x in [
            line("Android", "yomitsu-android.apk"),
            line("Linux (x64)", "yomitsu-linux-x64.tar.gz"),
            line("Windows (x64)", "yomitsu-windows-x64.zip"),
            line("macOS", "yomitsu-macos.dmg"),
            line("iOS", "yomitsu-ios-unsigned.ipa", f" • [AltStore Feed]({ALTSTORE_URL})"),
            line("Checksums", "SHA256SUMS.txt"),
        ]
        if x
    ]
    desc = "\n".join(lines) if lines else f"Release is live at {rel_url}"
    return {
        "username": "GitHub • YoMiTsu Releases",
        "avatar_url": GITHUB_LOGO_URL,
        "embeds": [
            {
                "author": _base_author(),
                "title": f"YoMiTsu {tag} Released!",
                "url": rel_url,
                "description": desc,
                "color": 0x10B981,
                "thumbnail": {"url": APP_ICON_URL},
                "footer": {"text": "Android • Linux • Windows • macOS • iOS"},
            }
        ],
    }


def _extract_latest_changelog(changelog_path: Path) -> tuple[str, str]:
    if not changelog_path.is_file():
        return ("Latest Changes", "No CHANGELOG.md found.")
    text = changelog_path.read_text(encoding="utf-8")
    matches = list(re.finditer(r"^##\s+(.+)$", text, flags=re.MULTILINE))
    if not matches:
        return ("Latest Changes", text.strip())
    first = matches[0]
    title = first.group(1).strip()
    start = first.end()
    end = matches[1].start() if len(matches) > 1 else len(text)
    body = text[start:end].strip()
    return (title, body or "See full release notes on GitHub.")


def _split_chunks(text: str, limit: int = DISCORD_DESC_LIMIT) -> list[str]:
    if len(text) <= limit:
        return [text]
    chunks: list[str] = []
    cur = ""
    for line in text.splitlines(keepends=True):
        if len(cur) + len(line) > limit and cur:
            chunks.append(cur.rstrip())
            cur = line
        else:
            cur += line
    if cur.strip():
        chunks.append(cur.rstrip())
    return chunks


def build_changelog_payloads(changelog_path: Path | None = None) -> list[dict]:
    path = changelog_path or Path(__file__).resolve().parent.parent / "CHANGELOG.md"
    heading, body = _extract_latest_changelog(path)
    chunks = _split_chunks(body)
    payloads: list[dict] = []
    for idx, chunk in enumerate(chunks):
        embed_title = (
            f"YoMiTsu Changelog — {heading}"
            if idx == 0
            else f"YoMiTsu Changelog — {heading} (part {idx + 1}/{len(chunks)})"
        )
        payloads.append(
            {
                "username": "GitHub • YoMiTsu Changelog",
                "avatar_url": GITHUB_LOGO_URL,
                "embeds": [
                    {
                        "author": _base_author(),
                        "title": embed_title,
                        "url": f"{REPO_URL}/blob/main/CHANGELOG.md",
                        "description": chunk,
                        "color": 0x6366F1,
                        "thumbnail": {"url": APP_ICON_URL},
                        "footer": {"text": "YoMiTsu Release Notes"},
                    }
                ],
            }
        )
    return payloads


def main() -> int:
    parser = argparse.ArgumentParser(description="Post YoMiTsu updates to Discord webhooks.")
    parser.add_argument(
        "--mode",
        choices=["commits", "release", "changelog", "all"],
        default="commits",
    )
    parser.add_argument("--tag", default=None, help="Optional release tag override.")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    modes = ["commits", "release", "changelog"] if args.mode == "all" else [args.mode]
    for mode in modes:
        if mode == "commits":
            _post_webhook(
                os.environ.get("DISCORD_COMMITS_WEBHOOK", ""),
                build_commits_payload(),
                args.dry_run,
                "commits",
            )
        elif mode == "release":
            _post_webhook(
                os.environ.get("DISCORD_RELEASE_WEBHOOK", ""),
                build_release_payload(args.tag),
                args.dry_run,
                "release",
            )
        elif mode == "changelog":
            url = os.environ.get("DISCORD_CHANGELOG_WEBHOOK", "")
            for payload in build_changelog_payloads():
                _post_webhook(url, payload, args.dry_run, "changelog")
    return 0


if __name__ == "__main__":
    sys.exit(main())
