#!/usr/bin/env python3
"""
Automated 12-hour Source Health Reporter for YoMiTsu Community Telegram
(`# Source Health & Requests`, thread_id from `config/telegram_topics.json`).
Reads `sources_bundle.json` (fetched from YoMitsuApp/yomitsu-parsers or local clone),
runs live reachability probes on top representative sources per panel, calculates
live/CF/offline counts + uptime % + average latency, and posts a clean dashboard report.
Never prints or logs `TELEGRAM_BOT_TOKEN`.
"""

from __future__ import annotations

import html
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request
from collections import Counter, defaultdict

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP_VERSION = "3.5.3"
BUNDLE_URL = "https://raw.githubusercontent.com/YoMitsuApp/yomitsu-parsers/main/sources_bundle.json"


def load_bundle() -> dict:
    local_candidates = [
        ROOT.parent / "yomitsu-parsers" / "sources_bundle.json",
        ROOT / "assets" / "sources_bundle.json",
    ]
    for p in local_candidates:
        if p.exists():
            return json.loads(p.read_text(encoding="utf-8"))
    with urllib.request.urlopen(BUNDLE_URL, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def probe_latency(url: str, timeout: int = 8) -> tuple[int, int]:
    t0 = time.monotonic()
    req = urllib.request.Request(
        url,
        method="HEAD",
        headers={"User-Agent": f"YoMiTsu-HealthBot/{APP_VERSION}"},
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, int((time.monotonic() - t0) * 1000)
    except urllib.error.HTTPError as e:
        return e.code, int((time.monotonic() - t0) * 1000)
    except Exception:
        return 0, int((time.monotonic() - t0) * 1000)


def build_report_html(bundle: dict) -> str:
    sources = bundle.get("sources", [])
    by_world: dict[str, list[dict]] = defaultdict(list)
    for s in sources:
        by_world[s.get("world", "unknown")].append(s)

    total = len(sources)
    live_total = sum(1 for s in sources if s.get("telemetry", {}).get("status") in ("live", "slow"))
    cf_total = sum(1 for s in sources if s.get("telemetry", {}).get("status") == "challenge")
    off_total = sum(1 for s in sources if s.get("telemetry", {}).get("status") == "offline")
    uptime_pct = (live_total / total * 100.0) if total else 0.0

    # Quick live latency probe across 1 flagship URL per core panel
    sample_probes = [
        ("Novel", "https://allnovel.org/"),
        ("Comic", "https://mangadex.org/"),
        ("Anime", "https://anilist.co/"),
        ("Donghua", "https://animexin.dev/"),
        ("Drama", "https://kisskh.is/"),
    ]
    latencies = []
    probe_lines = []
    for label, url in sample_probes:
        code, ms = probe_latency(url)
        icon = "🟢" if 200 <= code < 400 else ("🟡" if code in (403, 405, 429, 503) else "🔴")
        if ms > 0:
            latencies.append(ms)
        probe_lines.append(f"{icon} {label}: HTTP {code} ({ms} ms)")

    avg_ms = int(sum(latencies) / len(latencies)) if latencies else 0

    lines = [
        f"🩺 <b>YoMiTsu Source Health Report (v{APP_VERSION})</b>",
        f"<b>Overall:</b> {live_total}/{total} Live ({uptime_pct:.1f}%) • {cf_total} CF/Verify • {off_total} Offline",
        f"<b>Avg Probe Latency:</b> {avg_ms} ms\n",
        "<b>Panel Breakdown</b>",
    ]
    for w, items in sorted(by_world.items()):
        c = Counter(s.get("telemetry", {}).get("status", "unknown") for s in items)
        ok = c["live"] + c["slow"]
        lines.append(
            f"• <code>{html.escape(w)}</code>: {ok}/{len(items)} live"
            f" (CF: {c['challenge']}, Off: {c['offline']})"
        )

    lines.append("\n<b>Live Core Probes</b>")
    lines.extend(probe_lines)
    lines.append("\n<i>Next automated check in 12 hours.</i>")
    return "\n".join(lines)


def _load_env_token() -> str:
    env_tok = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
    if env_tok:
        return env_tok
    env_path = ROOT / ".env"
    if not env_path.exists():
        return ""
    found = ""
    for raw in env_path.read_text(encoding="utf-8").splitlines():
        s = raw.strip()
        if s.startswith("TELEGRAM_BOT_TOKEN="):
            val = s.split("=", 1)[1].strip().strip('"').strip("'").strip("()")
            if val and not val.startswith("<"):
                found = val
    return found


def main() -> int:
    bundle = load_bundle()
    report_html = build_report_html(bundle)

    if "--dry-run" in sys.argv:
        print(report_html)
        return 0

    token = _load_env_token()
    if not token:
        print("SKIP: TELEGRAM_BOT_TOKEN not set.")
        return 0

    cfg_path = ROOT / "config" / "telegram_topics.json"
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    chat_id = str(cfg.get("chat_id", "-1005685072238"))
    thread_id = (cfg.get("topics", {}).get("source_health", {}) or {}).get("message_thread_id")

    payload: dict = {
        "chat_id": chat_id,
        "text": report_html,
        "parse_mode": "HTML",
        "disable_web_page_preview": True,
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
            print(f"[SENT][source-health] HTTP {resp.status} chat={chat_id} thread={thread_id}")
            return 0
    except urllib.error.HTTPError as e:
        print(f"ERROR Telegram HTTP {e.code}: {e.read().decode('utf-8', errors='replace')}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
