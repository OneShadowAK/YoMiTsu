#!/usr/bin/env python3
"""
Posts a formatted release announcement with changelog summary and direct download
links into Telegram `# Releases & Changelogs` using `config/telegram_topics.json`.
Never logs or prints `TELEGRAM_BOT_TOKEN`.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent


def extract_changelog_section(tag: str) -> str:
    ver = tag.lstrip("vV")
    cl = ROOT / "CHANGELOG.md"
    if not cl.exists():
        return "See GitHub Release for full patch notes."
    text = cl.read_text(encoding="utf-8")
    pat = re.compile(rf"^##\s+\[?v?{re.escape(ver)}\]?[^\n]*\n(.*?)(?=^##\s+|\Z)", re.M | re.S)
    m = pat.search(text)
    if not m:
        return "See GitHub Release for full patch notes."
    raw = m.group(1).strip()
    # Keep Telegram HTML safe and comfortably below 4096 chars
    lines = []
    for line in raw.splitlines():
        s = line.strip()
        if not s:
            continue
        if s.startswith("### "):
            lines.append(f"\n<b>{html.escape(s[4:])}</b>")
        elif s.startswith("- "):
            clean = re.sub(r"\*\*(.*?)\*\*", r"\1", s[2:])
            clean = clean.replace("`", "")
            lines.append(f"• {html.escape(clean)}")
        else:
            lines.append(html.escape(s))
    joined = "\n".join(lines).strip()
    if len(joined) > 2200:
        joined = joined[:2180].rstrip() + "…"
    return joined


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", required=True)
    parser.add_argument("--repo", default="YoMitsuApp/YoMiTsu")
    args = parser.parse_args()

    token = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
    if not token:
        print("SKIP: TELEGRAM_BOT_TOKEN not configured.")
        return 0

    cfg_path = ROOT / "config" / "telegram_topics.json"
    if not cfg_path.exists():
        print("SKIP: config/telegram_topics.json missing.")
        return 0
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    chat_id = str(cfg.get("chat_id", "-1005685072238"))
    thread_id = (cfg.get("topics", {}).get("releases", {}) or {}).get("message_thread_id")

    tag = args.tag
    rel_base = f"https://github.com/{args.repo}/releases/download/{tag}"
    rel_page = f"https://github.com/{args.repo}/releases/tag/{tag}"
    notes = extract_changelog_section(tag)

    text = (
        f"🚀 <b>YoMiTsu {html.escape(tag)} Released!</b>\n"
        f"{notes}\n\n"
        f"<b>Direct Downloads</b>\n"
        f"• <a href=\"{rel_base}/yomitsu-android.apk\">Android APK</a>\n"
        f"• <a href=\"{rel_base}/yomitsu-linux-x64.tar.gz\">Linux x64 (.tar.gz)</a>\n"
        f"• <a href=\"{rel_base}/yomitsu-windows-x64.zip\">Windows x64 (.zip)</a>\n"
        f"• <a href=\"{rel_base}/yomitsu-macos.dmg\">macOS (.dmg)</a>\n"
        f"• <a href=\"{rel_base}/yomitsu-ios-unsigned.ipa\">iOS Unsigned (.ipa)</a>\n"
        f"• <a href=\"{rel_base}/SHA256SUMS.txt\">SHA256SUMS.txt</a>"
    )

    payload: dict = {
        "chat_id": chat_id,
        "text": text,
        "parse_mode": "HTML",
        "disable_web_page_preview": True,
        "reply_markup": {
            "inline_keyboard": [
                [{"text": f"Open {tag} Release", "url": rel_page}],
                [{"text": "Report Bug / Issue", "url": f"https://github.com/{args.repo}/issues"}],
            ]
        },
    }
    if thread_id:
        payload["message_thread_id"] = thread_id

    req = urllib.request.Request(
        f"https://api.telegram.org/bot{token}/sendMessage",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            print(f"[SENT][telegram] HTTP {resp.status} chat={chat_id} thread={thread_id}")
            return 0
    except urllib.error.HTTPError as e:
        print(f"ERROR Telegram HTTP {e.code}: {e.read().decode('utf-8', errors='replace')}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
