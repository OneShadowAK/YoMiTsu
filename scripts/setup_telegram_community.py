#!/usr/bin/env python3
"""
Creates & configures YoMiTsu Community Telegram Forum Topics inside `-1005685072238`,
posts & pins welcome/rules guides, exports the permanent invite link, and writes
git-safe `config/telegram_topics.json` (zero secrets stored).
"""

from __future__ import annotations

import json
import os
import pathlib
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_CHAT_ID = "-1005685072238"

# Allowed Telegram icon_color RGB values per Bot API documentation:
# 0x6FB9F0 (blue), 0xFFD67E (yellow), 0xCB86DB (purple),
# 0x8EEE98 (green), 0xFF93B2 (pink), 0xFB6F5F (red)
TOPICS = [
    (
        "releases",
        "Releases & Changelogs",
        0x6FB9F0,
        (
            "🚀 <b>Releases &amp; Changelogs</b>\n\n"
            "Automated release announcements from <b>YoMiTsuApp/YoMiTsu</b> land here with "
            "direct download links for Android, Linux, Windows, macOS, and iOS plus SHA-256 checksums.\n\n"
            "• GitHub Releases: https://github.com/YoMiTsuApp/YoMiTsu/releases\n"
            "• Report an issue: https://github.com/YoMiTsuApp/YoMiTsu/issues"
        ),
    ),
    (
        "source_health",
        "Source Health & Requests",
        0x8EEE98,
        (
            "🩺 <b>Source Health &amp; Requests</b>\n\n"
            "Track live scraper status, domain migrations, Cloudflare changes, and request new sources.\n\n"
            "When reporting a broken source, please include:\n"
            "1. Panel (Novel / Comic / Anime / Donghua / Drama)\n"
            "2. Source name &amp; series URL\n"
            "3. Error shown or screenshot"
        ),
    ),
    (
        "support",
        "Support & Bug Reports",
        0xFB6F5F,
        (
            "🛠 <b>Support &amp; Bug Reports</b>\n\n"
            "Need help with setup, OTA updates, readers, players, TTS, or translation? Ask here!\n"
            "You can also file structured bugs directly from <b>YoMiTsu → Settings → Report Issue</b>."
        ),
    ),
    (
        "donghua_novels",
        "Donghua & Novels",
        0xFFD67E,
        (
            "🐉 <b>Donghua &amp; Novels</b>\n\n"
            "Share cultivation epics, web novels, CN/JP/KR translations, Qidian finds, and donghua episodes.\n"
            "Use spoiler tags (<code>||spoiler||</code>) when discussing plot twists."
        ),
    ),
    (
        "comics_drama",
        "Comics & Drama",
        0xCB86DB,
        (
            "📚 <b>Comics &amp; Drama</b>\n\n"
            "Discuss manga, manhwa, manhua, K-Dramas, C-Dramas, J-Dramas, and recommendations.\n"
            "Keep discussions respectful and mark spoilers clearly."
        ),
    ),
]

GENERAL_WELCOME = (
    "👋 <b>Welcome to YoMiTsu Community!</b>\n\n"
    "Official community hub for <b>YoMiTsu (ヨミツ)</b> — cross-platform Novel, Comic, Anime, "
    "Donghua &amp; Drama reader, player, translator, and tracker.\n\n"
    "<b>Forum Topics</b>\n"
    "• <b>Releases &amp; Changelogs</b> — Automated build drops &amp; patch notes\n"
    "• <b>Source Health &amp; Requests</b> — Broken sources, mirrors &amp; requests\n"
    "• <b>Support &amp; Bug Reports</b> — Help &amp; troubleshooting\n"
    "• <b>Donghua &amp; Novels</b> — Donghua, web novels &amp; translations\n"
    "• <b>Comics &amp; Drama</b> — Manga, manhwa, manhua &amp; Asian drama\n\n"
    "<b>Community Rules</b>\n"
    "1. Be respectful — no harassment, spam, or unsolicited promos.\n"
    "2. Keep posts in their matching topic and use spoiler tags.\n"
    "3. Never share personal tokens, API keys, or private credentials.\n"
    "4. Report crashes/bugs via <b>Settings → Report Issue</b> on GitHub.\n\n"
    "🔗 GitHub: https://github.com/YoMiTsuApp/YoMiTsu"
)


def load_env_file(path: pathlib.Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip().strip('"').strip("'").strip("()")
        if v:
            values[k] = v
    return values


def tg_call(token: str, method: str, payload: dict) -> dict:
    url = f"https://api.telegram.org/bot{token}/{method}"
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        try:
            return json.loads(body)
        except Exception:
            return {"ok": False, "error_code": e.code, "description": body}


def main() -> int:
    env_file = load_env_file(ROOT / ".env")
    token = os.environ.get("TELEGRAM_BOT_TOKEN") or env_file.get("TELEGRAM_BOT_TOKEN") or ""
    chat_id = os.environ.get("TELEGRAM_CHAT_ID") or env_file.get("TELEGRAM_CHAT_ID") or DEFAULT_CHAT_ID
    if not token:
        print("ERROR: TELEGRAM_BOT_TOKEN not found in environment or .env", file=sys.stderr)
        return 1

    # Always allow overriding to YoMiTsu Community target if .env points to a personal DM
    if len(sys.argv) > 1 and sys.argv[1].strip():
        chat_id = sys.argv[1].strip()
    elif not chat_id.startswith("-100"):
        chat_id = DEFAULT_CHAT_ID

    me = tg_call(token, "getMe", {})
    if not me.get("ok"):
        print(f"ERROR getMe failed: {me.get('description')}", file=sys.stderr)
        return 1
    bot_user = me["result"].get("username", "bot")
    print(f"Bot authenticated: @{bot_user}")

    chat = tg_call(token, "getChat", {"chat_id": chat_id})
    if not chat.get("ok"):
        print(
            f"ERROR getChat({chat_id}) failed: {chat.get('error_code')} {chat.get('description')}",
            file=sys.stderr,
        )
        return 1
    chat_title = chat["result"].get("title", "YoMiTsu Community")
    is_forum = bool(chat["result"].get("is_forum"))
    print(f"Chat: {chat_title} | id={chat_id} | is_forum={is_forum}")

    config_path = ROOT / "config" / "telegram_topics.json"
    existing_topics: dict[str, dict] = {}
    if config_path.exists():
        try:
            old = json.loads(config_path.read_text(encoding="utf-8"))
            if str(old.get("chat_id")) == str(chat_id):
                existing_topics = old.get("topics", {})
        except Exception:
            pass

    topics_out: dict[str, dict] = {}

    # Post & pin welcome guide inside # General (message_thread_id=1)
    if is_forum:
        gen_msg = tg_call(
            token,
            "sendMessage",
            {
                "chat_id": chat_id,
                "message_thread_id": 1,
                "text": GENERAL_WELCOME,
                "parse_mode": "HTML",
                "disable_web_page_preview": True,
            },
        )
        if not gen_msg.get("ok"):
            # Fallback without message_thread_id for General topic on some groups
            gen_msg = tg_call(
                token,
                "sendMessage",
                {
                    "chat_id": chat_id,
                    "text": GENERAL_WELCOME,
                    "parse_mode": "HTML",
                    "disable_web_page_preview": True,
                },
            )
    else:
        gen_msg = tg_call(
            token,
            "sendMessage",
            {
                "chat_id": chat_id,
                "text": GENERAL_WELCOME,
                "parse_mode": "HTML",
                "disable_web_page_preview": True,
            },
        )

    if gen_msg.get("ok"):
        mid = gen_msg["result"]["message_id"]
        tg_call(token, "pinChatMessage", {"chat_id": chat_id, "message_id": mid, "disable_notification": True})
        print(f"General welcome posted & pinned (message_id={mid})")
    else:
        print(f"WARN General welcome failed: {gen_msg.get('description')}")

    for key, name, color, welcome_html in TOPICS:
        prev = existing_topics.get(key)
        thread_id = prev.get("message_thread_id") if isinstance(prev, dict) else None
        if not thread_id:
            res = tg_call(
                token,
                "createForumTopic",
                {"chat_id": chat_id, "name": name, "icon_color": color},
            )
            if res.get("ok"):
                thread_id = res["result"]["message_thread_id"]
                print(f"Created topic '{name}' -> thread_id={thread_id}")
            else:
                print(f"WARN createForumTopic('{name}') failed: {res.get('description')}")
                topics_out[key] = {"name": name, "icon_color": color, "message_thread_id": None}
                continue
        else:
            print(f"Reusing topic '{name}' -> thread_id={thread_id}")

        topics_out[key] = {
            "name": name,
            "icon_color": color,
            "message_thread_id": thread_id,
        }
        msg = tg_call(
            token,
            "sendMessage",
            {
                "chat_id": chat_id,
                "message_thread_id": thread_id,
                "text": welcome_html,
                "parse_mode": "HTML",
                "disable_web_page_preview": True,
            },
        )
        if msg.get("ok"):
            mid = msg["result"]["message_id"]
            tg_call(token, "pinChatMessage", {"chat_id": chat_id, "message_id": mid, "disable_notification": True})
            print(f"  Pinned welcome in '{name}' (message_id={mid})")
        else:
            print(f"  WARN welcome in '{name}' failed: {msg.get('description')}")

    invite = tg_call(token, "exportChatInviteLink", {"chat_id": chat_id})
    invite_link = invite.get("result") if invite.get("ok") else None
    if invite_link:
        print(f"Exported invite link: {invite_link}")
    else:
        print(f"WARN exportChatInviteLink failed: {invite.get('description')}")
        invite_link = chat["result"].get("invite_link")

    config_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "chat_id": str(chat_id),
        "chat_title": chat_title,
        "bot_username": bot_user,
        "is_forum": is_forum,
        "general_thread_id": 1,
        "invite_link": invite_link,
        "topics": topics_out,
    }
    config_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {config_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
