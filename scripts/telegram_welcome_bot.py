#!/usr/bin/env python3
"""
YoMiTsu Community Welcome & 5-Strike Automated Moderation Bot (-1005685072238).

Features:
1. Open instant join verification (`creates_join_request=False`) & bot permission audit
   (`can_delete_messages`, `can_restrict_members`).
2. Owner/Admin moderation commands across all topics (reply to user message):
   - `/warn [reason]` (auto-bans at 5 strikes)
   - `/mute [minutes]` (defaults to 60 minutes)
   - `/unmute`
   - `/kick [reason]`
   - `/ban [reason]`
3. Real-time 5-strike automated harmful content filter across all topics
   (`message` + `edited_message`, exempting group `creator` and `administrator`):
   - Configurable rules loaded from `config/moderation_rules.json` (hot-reloaded)
   - Immediate `deleteMessage` on offending content
   - Persistent SQLite strike tracker in `.cache/telegram_strikes.db`
   - Strikes 1-4: warning notice auto-deleted after 45s
   - Strike 5: automatic `banChatMember(revoke_messages=True)` + action log
4. 60-second auto-delete welcome card in `# General` (`message_thread_id: 1`)
   for `new_chat_members` (excluding bots).
5. `--pin-guide`: posts and pins permanent Start Here & Community Directory in `# General`.

Never prints or logs `TELEGRAM_BOT_TOKEN`.
"""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import os
import pathlib
import re
import signal
import sqlite3
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOPICS_FILE = ROOT / "config" / "telegram_topics.json"
RULES_FILE = ROOT / "config" / "moderation_rules.json"
STRIKES_DB = ROOT / ".cache" / "telegram_strikes.db"
LATEST_RELEASE_URL = "https://github.com/YoMitsuApp/YoMiTsu/releases/latest"

_STOP_EVENT = threading.Event()


def load_env_value(key: str, default: str = "") -> str:
    val = os.environ.get(key, "").strip()
    if val and not val.startswith("<"):
        return val
    env_path = ROOT / ".env"
    if env_path.exists():
        for raw_line in env_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == key:
                cleaned = v.strip().strip("'\"")
                if cleaned and not cleaned.startswith("<"):
                    return cleaned
    return default


def load_topics_config() -> dict[str, Any]:
    return json.loads(TOPICS_FILE.read_text(encoding="utf-8"))


class ModerationRules:
    def __init__(self, path: pathlib.Path = RULES_FILE) -> None:
        self.path = path
        self._mtime = -1.0
        self.raw: dict[str, Any] = {}
        self._compiled: list[tuple[str, str, list[str], list[re.Pattern[str]]]] = []
        self._allowed_tg: set[str] = set()
        self.reload_if_needed()

    def reload_if_needed(self) -> None:
        try:
            st = self.path.stat()
        except FileNotFoundError:
            return
        if st.st_mtime == self._mtime:
            return
        data = json.loads(self.path.read_text(encoding="utf-8"))
        self.raw = data
        self._allowed_tg = {x.lower().strip() for x in data.get("allowed_telegram_refs", [])}
        compiled = []
        for cat_key, cfg in data.get("categories", {}).items():
            label = str(cfg.get("label", cat_key))
            kws = [str(k).lower().strip() for k in cfg.get("keywords", []) if str(k).strip()]
            pats = [re.compile(str(p), re.IGNORECASE) for p in cfg.get("regex_patterns", [])]
            compiled.append((cat_key, label, kws, pats))
        self._compiled = compiled
        self._mtime = st.st_mtime

    @property
    def max_strikes(self) -> int:
        return int(self.raw.get("max_strikes", 5))

    @property
    def warning_auto_delete_seconds(self) -> int:
        return int(self.raw.get("warning_auto_delete_seconds", 45))

    @property
    def welcome_auto_delete_seconds(self) -> int:
        return int(self.raw.get("welcome_auto_delete_seconds", 60))

    @property
    def default_mute_minutes(self) -> int:
        return int(self.raw.get("default_mute_minutes", 60))

    def _is_allowed_invite(self, matched: str) -> bool:
        low = matched.lower().strip()
        return any(ref in low for ref in self._allowed_tg if ref)

    def scan_text(self, text: str) -> tuple[str, str] | None:
        """Returns `(category_key, reason_label)` if harmful content is detected, else `None`."""
        self.reload_if_needed()
        if not text:
            return None
        low = text.lower()
        for cat_key, label, kws, pats in self._compiled:
            for kw in kws:
                if kw in low:
                    return cat_key, label
            for pat in pats:
                for m in pat.finditer(text):
                    matched = m.group(0)
                    if cat_key == "unauthorized_telegram_invite" and self._is_allowed_invite(matched):
                        continue
                    return cat_key, label
        return None


def extract_message_scannable_text(msg: dict[str, Any]) -> str:
    parts: list[str] = []
    for field in ("text", "caption"):
        val = msg.get(field)
        if isinstance(val, str) and val.strip():
            parts.append(val)
    for ent_field in ("entities", "caption_entities"):
        for ent in msg.get(ent_field) or []:
            url = ent.get("url")
            if isinstance(url, str) and url.strip():
                parts.append(url)
    # Forwarded spam metadata
    fwd_title = (msg.get("forward_from_chat") or {}).get("title")
    if isinstance(fwd_title, str) and fwd_title.strip():
        parts.append(fwd_title)
    fwd_username = (msg.get("forward_from_chat") or {}).get("username")
    if isinstance(fwd_username, str) and fwd_username.strip():
        parts.append(f"t.me/{fwd_username}")
    return "\n".join(parts)


class StrikeStore:
    def __init__(self, db_path: pathlib.Path = STRIKES_DB) -> None:
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(str(self.db_path), timeout=15)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_schema(self) -> None:
        with self._lock, self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS strikes (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    chat_id TEXT NOT NULL,
                    user_id INTEGER NOT NULL,
                    username TEXT,
                    first_name TEXT,
                    strike_count INTEGER NOT NULL,
                    reason TEXT NOT NULL,
                    topic_id INTEGER,
                    source TEXT NOT NULL DEFAULT 'auto',
                    timestamp TEXT NOT NULL
                );
                CREATE INDEX IF NOT EXISTS idx_strikes_chat_user
                    ON strikes (chat_id, user_id);

                CREATE TABLE IF NOT EXISTS bans (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    chat_id TEXT NOT NULL,
                    user_id INTEGER NOT NULL,
                    username TEXT,
                    first_name TEXT,
                    reason TEXT NOT NULL,
                    banned_at TEXT NOT NULL
                );
                """
            )

    def current_strikes(self, chat_id: str, user_id: int) -> int:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                """
                SELECT MAX(strike_count) AS cnt
                FROM strikes
                WHERE chat_id = ? AND user_id = ?
                """,
                (str(chat_id), int(user_id)),
            ).fetchone()
            return int(row["cnt"]) if row and row["cnt"] is not None else 0

    def add_strike(
        self,
        *,
        chat_id: str,
        user_id: int,
        username: str | None,
        first_name: str,
        reason: str,
        topic_id: int | None,
        source: str = "auto",
    ) -> int:
        now = dt.datetime.now(dt.timezone.utc).isoformat()
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT MAX(strike_count) AS cnt FROM strikes WHERE chat_id = ? AND user_id = ?",
                (str(chat_id), int(user_id)),
            ).fetchone()
            next_count = (int(row["cnt"]) if row and row["cnt"] is not None else 0) + 1
            conn.execute(
                """
                INSERT INTO strikes (chat_id, user_id, username, first_name, strike_count, reason, topic_id, source, timestamp)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    str(chat_id),
                    int(user_id),
                    username or "",
                    first_name,
                    next_count,
                    reason,
                    topic_id,
                    source,
                    now,
                ),
            )
            return next_count

    def record_ban(
        self,
        *,
        chat_id: str,
        user_id: int,
        username: str | None,
        first_name: str,
        reason: str,
    ) -> None:
        now = dt.datetime.now(dt.timezone.utc).isoformat()
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                INSERT INTO bans (chat_id, user_id, username, first_name, reason, banned_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (str(chat_id), int(user_id), username or "", first_name, reason, now),
            )

    def reset_user_strikes(self, chat_id: str, user_id: int) -> None:
        with self._lock, self._connect() as conn:
            conn.execute(
                "DELETE FROM strikes WHERE chat_id = ? AND user_id = ?",
                (str(chat_id), int(user_id)),
            )


class TelegramApiClient:
    def __init__(self, token: str) -> None:
        self._token = token
        self._base = f"https://api.telegram.org/bot{token}"

    def call(
        self,
        method: str,
        payload: dict[str, Any] | None = None,
        timeout: int = 35,
    ) -> dict[str, Any]:
        url = f"{self._base}/{method}"
        body = json.dumps(payload or {}).encode("utf-8")
        req = urllib.request.Request(
            url,
            data=body,
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            raw = e.read().decode("utf-8", errors="replace")
            try:
                return json.loads(raw)
            except Exception:
                return {"ok": False, "error_code": e.code, "description": raw[:200]}
        except Exception as exc:
            # Never leak bot token from exception strings or URLs.
            msg = str(exc).replace(self._token, "<REDACTED>")
            return {"ok": False, "description": msg}


def mention_html(user: dict[str, Any]) -> str:
    uid = int(user["id"])
    name = html.escape(str(user.get("first_name") or user.get("username") or "Member"))
    return f'<a href="tg://user?id={uid}">{name}</a>'


class YoMiTsuCommunityBot:
    def __init__(
        self,
        api: TelegramApiClient,
        topics_cfg: dict[str, Any],
        rules: ModerationRules,
        store: StrikeStore,
    ) -> None:
        self.api = api
        self.cfg = topics_cfg
        self.chat_id = str(topics_cfg["chat_id"])
        self.general_thread_id = int(topics_cfg.get("general_thread_id", 1))
        self.rules = rules
        self.store = store
        self.bot_user_id: int | None = None
        self._admin_cache: dict[int, tuple[bool, float]] = {}

    def verify_startup(self) -> bool:
        me = self.api.call("getMe", timeout=15)
        if not me.get("ok"):
            print(f"[ERROR] getMe failed: {me.get('description')}", file=sys.stderr)
            return False
        bot = me["result"]
        self.bot_user_id = int(bot["id"])
        print(f"[OK] Connected as @{bot.get('username')} (id={self.bot_user_id})")

        chat = self.api.call("getChat", {"chat_id": self.chat_id}, timeout=15)
        if not chat.get("ok"):
            print(f"[ERROR] getChat({self.chat_id}) failed: {chat.get('description')}", file=sys.stderr)
            return False
        chat_obj = chat["result"]
        print(f"[OK] Target chat: {chat_obj.get('title')} ({self.chat_id}), is_forum={chat_obj.get('is_forum')}")

        member = self.api.call(
            "getChatMember",
            {"chat_id": self.chat_id, "user_id": self.bot_user_id},
            timeout=15,
        )
        if member.get("ok"):
            m = member["result"]
            status = m.get("status")
            can_del = bool(m.get("can_delete_messages", False))
            can_res = bool(m.get("can_restrict_members", False))
            can_pin = bool(m.get("can_pin_messages", False))
            can_inv = bool(m.get("can_invite_users", False))
            print(
                f"[PERMS] status={status} can_delete_messages={can_del} "
                f"can_restrict_members={can_res} can_pin_messages={can_pin} can_invite_users={can_inv}"
            )
            if not (can_del and can_res):
                print(
                    "[WARN] Bot is missing can_delete_messages or can_restrict_members! "
                    "Grant both in Group Settings -> Administrators.",
                    file=sys.stderr,
                )
        else:
            print(f"[WARN] Could not inspect bot permissions: {member.get('description')}", file=sys.stderr)

        # Verify current primary invite link without rotating/revoking it via exportChatInviteLink.
        invite_link = str(chat_obj.get("invite_link") or self.cfg.get("invite_link") or "").strip()
        if invite_link:
            edited = self.api.call(
                "editChatInviteLink",
                {
                    "chat_id": self.chat_id,
                    "invite_link": invite_link,
                    "creates_join_request": False,
                },
                timeout=15,
            )
            if edited.get("ok"):
                res = edited["result"]
                print(
                    f"[INVITE] Verified open instant join: {res.get('invite_link')} "
                    f"(creates_join_request={res.get('creates_join_request')})"
                )
            else:
                desc = str(edited.get("description", ""))
                if any(tok in desc.upper() for tok in ("PRIMARY", "CANT_EDIT", "CAN'T EDIT", "INVITE_HASH_EXPIRED", "NOT FOUND")):
                    print(
                        f"[INVITE] Active chat invite link ({invite_link}) — "
                        "read-only primary/external link (open instant join, creates_join_request=False)."
                    )
                else:
                    print(f"[INVITE] Active chat invite link: {invite_link} (check note: {desc})")
        return True

    def is_admin(self, user_id: int) -> bool:
        now = time.monotonic()
        cached = self._admin_cache.get(user_id)
        if cached and now < cached[1]:
            return cached[0]
        res = self.api.call(
            "getChatMember",
            {"chat_id": self.chat_id, "user_id": user_id},
            timeout=15,
        )
        ok = False
        if res.get("ok"):
            status = res["result"].get("status")
            ok = status in ("creator", "administrator")
        self._admin_cache[user_id] = (ok, now + 60.0)
        return ok

    def schedule_delete(self, message_id: int, delay_seconds: int) -> None:
        def _do_delete() -> None:
            self.api.call(
                "deleteMessage",
                {"chat_id": self.chat_id, "message_id": message_id},
                timeout=15,
            )

        t = threading.Timer(max(1, delay_seconds), _do_delete)
        t.daemon = True
        t.start()

    def build_directory_html(self) -> str:
        topics = self.cfg.get("topics", {})
        invite = html.escape(str(self.cfg.get("invite_link", "https://t.me/+QL-ESawMITQ0M2I1")))
        rel_name = html.escape(topics.get("releases", {}).get("name", "Releases & Changelogs"))
        hlth_name = html.escape(topics.get("source_health", {}).get("name", "Source Health & Requests"))
        sup_name = html.escape(topics.get("support", {}).get("name", "Support & Bug Reports"))
        dn_name = html.escape(topics.get("donghua_novels", {}).get("name", "Donghua & Novels"))
        cd_name = html.escape(topics.get("comics_drama", {}).get("name", "Comics & Drama"))
        return (
            "🧭 <b>Start Here • YoMiTsu Community Directory</b>\n\n"
            "Welcome! Join link is <b>open & instant</b> (no approval wait): "
            f"<a href=\"{invite}\">Join YoMiTsu Community</a>\n\n"
            "<b>📂 Forum Topics</b>\n"
            f"• 📢 <b># {rel_name}</b> — Automated release builds & changelogs\n"
            f"• 🩺 <b># {hlth_name}</b> — 12-hour live source status & site requests\n"
            f"• 🛠 <b># {sup_name}</b> — Troubleshooting, help & bug reports\n"
            f"• 🐉 <b># {dn_name}</b> — Donghua, cultivation novels & Qidian TL\n"
            f"• 📚 <b># {cd_name}</b> — Manga, manhwa, manhua & Asian dramas\n\n"
            "<b>🔗 Official Links</b>\n"
            f"• <a href=\"{LATEST_RELEASE_URL}\">Latest GitHub Release</a>\n"
            "• <a href=\"https://github.com/YoMitsuApp/YoMiTsu/issues\">GitHub Issues</a>\n"
            "• Email: <code>yomitsuapp@gmail.com</code>\n\n"
            "<b>🛡 Community Rules & 5-Strike Auto-Moderation</b>\n"
            "1. No NSFW/adult content, hate speech, harassment, violence, or self-harm.\n"
            "2. No phishing, crypto/scam spam, malware/fake APK links, or external invite spam.\n"
            "3. Harmful messages are <b>deleted immediately</b> with an automated warning.\n"
            "4. <b>5/5 strikes = automatic ban & removal</b> (warnings auto-clean after 45s).\n"
            "5. Admin reply commands: <code>/warn</code>, <code>/mute [min]</code>, "
            "<code>/unmute</code>, <code>/kick</code>, <code>/ban</code>."
        )

    def post_and_pin_guide(self) -> bool:
        payload = {
            "chat_id": self.chat_id,
            "message_thread_id": self.general_thread_id,
            "text": self.build_directory_html(),
            "parse_mode": "HTML",
            "disable_web_page_preview": True,
        }
        sent = self.api.call("sendMessage", payload, timeout=20)
        if not sent.get("ok"):
            # Fallback if Telegram rejects message_thread_id=1 on default General topic
            payload.pop("message_thread_id", None)
            sent = self.api.call("sendMessage", payload, timeout=20)
        if not sent.get("ok"):
            print(f"[ERROR] Failed to post guide: {sent.get('description')}", file=sys.stderr)
            return False
        msg_id = int(sent["result"]["message_id"])
        pinned = self.api.call(
            "pinChatMessage",
            {
                "chat_id": self.chat_id,
                "message_id": msg_id,
                "disable_notification": True,
            },
            timeout=15,
        )
        if pinned.get("ok"):
            print(f"[OK] Posted and pinned directory message_id={msg_id} in # General.")
            return True
        print(f"[WARN] Posted guide message_id={msg_id}, but pin failed: {pinned.get('description')}", file=sys.stderr)
        return False

    def handle_new_members(self, msg: dict[str, Any]) -> None:
        members = msg.get("new_chat_members") or []
        humans = [m for m in members if not m.get("is_bot")]
        if not humans:
            return
        mentions = ", ".join(mention_html(m) for m in humans)
        topics = self.cfg.get("topics", {})
        text = (
            f"👋 Welcome to <b>YoMiTsu Community</b>, {mentions}!\n\n"
            "Jump into our topics:\n"
            f"• <b># {html.escape(topics.get('releases', {}).get('name', 'Releases & Changelogs'))}</b>\n"
            f"• <b># {html.escape(topics.get('source_health', {}).get('name', 'Source Health & Requests'))}</b>\n"
            f"• <b># {html.escape(topics.get('support', {}).get('name', 'Support & Bug Reports'))}</b>\n"
            f"• <b># {html.escape(topics.get('donghua_novels', {}).get('name', 'Donghua & Novels'))}</b>\n"
            f"• <b># {html.escape(topics.get('comics_drama', {}).get('name', 'Comics & Drama'))}</b>\n\n"
            f"📦 <a href=\"{LATEST_RELEASE_URL}\">Latest Release</a> • Please read the pinned guide in # General.\n"
            f"<i>(This welcome card auto-deletes in {self.rules.welcome_auto_delete_seconds}s.)</i>"
        )
        payload: dict[str, Any] = {
            "chat_id": self.chat_id,
            "message_thread_id": self.general_thread_id,
            "text": text,
            "parse_mode": "HTML",
            "disable_web_page_preview": True,
        }
        sent = self.api.call("sendMessage", payload, timeout=15)
        if not sent.get("ok"):
            payload.pop("message_thread_id", None)
            sent = self.api.call("sendMessage", payload, timeout=15)
        if sent.get("ok"):
            mid = int(sent["result"]["message_id"])
            self.schedule_delete(mid, self.rules.welcome_auto_delete_seconds)

    def _send_topic_notice(self, thread_id: int | None, text: str, auto_delete_s: int | None = None) -> None:
        payload: dict[str, Any] = {
            "chat_id": self.chat_id,
            "text": text,
            "parse_mode": "HTML",
            "disable_web_page_preview": True,
        }
        if thread_id is not None and thread_id != 1:
            payload["message_thread_id"] = thread_id
        sent = self.api.call("sendMessage", payload, timeout=15)
        if sent.get("ok") and auto_delete_s:
            self.schedule_delete(int(sent["result"]["message_id"]), auto_delete_s)

    def apply_strike(
        self,
        *,
        target_user: dict[str, Any],
        reason: str,
        thread_id: int | None,
        source: str,
    ) -> None:
        uid = int(target_user["id"])
        first_name = str(target_user.get("first_name") or target_user.get("username") or "Member")
        username = target_user.get("username")
        strikes = self.store.add_strike(
            chat_id=self.chat_id,
            user_id=uid,
            username=username,
            first_name=first_name,
            reason=reason,
            topic_id=thread_id,
            source=source,
        )
        max_s = self.rules.max_strikes
        m_html = mention_html(target_user)

        if strikes >= max_s:
            self.api.call(
                "banChatMember",
                {
                    "chat_id": self.chat_id,
                    "user_id": uid,
                    "revoke_messages": True,
                },
                timeout=15,
            )
            self.store.record_ban(
                chat_id=self.chat_id,
                user_id=uid,
                username=username,
                first_name=first_name,
                reason=f"Reached {strikes}/{max_s} strikes ({reason})",
            )
            self.store.reset_user_strikes(self.chat_id, uid)
            self._send_topic_notice(
                thread_id,
                f"🚫 {m_html} has been removed and blocked after {max_s}/{max_s} content warnings.",
            )
        else:
            self._send_topic_notice(
                thread_id,
                f"⚠️ Warning {strikes}/{max_s} — Your message was removed for violating community rules "
                f"({html.escape(reason)}). Reaching {max_s} warnings will result in an automatic ban.\n"
                f"Member: {m_html}",
                auto_delete_s=self.rules.warning_auto_delete_seconds,
            )

    def handle_admin_command(self, msg: dict[str, Any], sender: dict[str, Any], text: str) -> bool:
        parts = text.strip().split(maxsplit=1)
        raw_cmd = parts[0].split("@", 1)[0].lower()
        if raw_cmd not in ("/warn", "/mute", "/unmute", "/kick", "/ban"):
            return False

        sender_id = int(sender["id"])
        thread_id = msg.get("message_thread_id")
        if not self.is_admin(sender_id):
            self._send_topic_notice(thread_id, "Only group owners and administrators can use moderation commands.", auto_delete_s=15)
            return True

        reply = msg.get("reply_to_message")
        target = (reply or {}).get("from")
        if not target or target.get("is_bot"):
            self._send_topic_notice(
                thread_id,
                f"Reply to a member's message to use <code>{html.escape(raw_cmd)}</code>.",
                auto_delete_s=20,
            )
            return True

        target_id = int(target["id"])
        if self.is_admin(target_id):
            self._send_topic_notice(
                thread_id,
                "Cannot apply moderation actions to group owners or administrators.",
                auto_delete_s=20,
            )
            return True

        arg = parts[1].strip() if len(parts) > 1 else ""
        t_mention = mention_html(target)

        if raw_cmd == "/warn":
            reason = arg or "Community rules violation (admin warning)"
            if reply and reply.get("message_id"):
                self.api.call(
                    "deleteMessage",
                    {"chat_id": self.chat_id, "message_id": int(reply["message_id"])},
                    timeout=15,
                )
            self.apply_strike(target_user=target, reason=reason, thread_id=thread_id, source="admin")
        elif raw_cmd == "/mute":
            minutes = self.rules.default_mute_minutes
            if arg:
                m = re.match(r"^(\d+)", arg)
                if m:
                    minutes = max(1, min(int(m.group(1)), 525600))
            until_ts = int(time.time()) + minutes * 60
            res = self.api.call(
                "restrictChatMember",
                {
                    "chat_id": self.chat_id,
                    "user_id": target_id,
                    "until_date": until_ts,
                    "permissions": {
                        "can_send_messages": False,
                        "can_send_audios": False,
                        "can_send_documents": False,
                        "can_send_photos": False,
                        "can_send_videos": False,
                        "can_send_video_notes": False,
                        "can_send_voice_notes": False,
                        "can_send_polls": False,
                        "can_send_other_messages": False,
                        "can_add_web_page_previews": False,
                    },
                },
                timeout=15,
            )
            if res.get("ok"):
                self._send_topic_notice(thread_id, f"🔇 {t_mention} has been muted for {minutes} minute(s).")
            else:
                self._send_topic_notice(thread_id, f"Mute failed: {html.escape(str(res.get('description')))}", auto_delete_s=20)
        elif raw_cmd == "/unmute":
            res = self.api.call(
                "restrictChatMember",
                {
                    "chat_id": self.chat_id,
                    "user_id": target_id,
                    "permissions": {
                        "can_send_messages": True,
                        "can_send_audios": True,
                        "can_send_documents": True,
                        "can_send_photos": True,
                        "can_send_videos": True,
                        "can_send_video_notes": True,
                        "can_send_voice_notes": True,
                        "can_send_polls": True,
                        "can_send_other_messages": True,
                        "can_add_web_page_previews": True,
                    },
                },
                timeout=15,
            )
            if res.get("ok"):
                self._send_topic_notice(thread_id, f"🔊 {t_mention} has been unmuted and can message again.")
            else:
                self._send_topic_notice(thread_id, f"Unmute failed: {html.escape(str(res.get('description')))}", auto_delete_s=20)
        elif raw_cmd == "/kick":
            reason = arg or "Removed by administrator"
            res = self.api.call(
                "banChatMember",
                {"chat_id": self.chat_id, "user_id": target_id},
                timeout=15,
            )
            if res.get("ok"):
                self.api.call(
                    "unbanChatMember",
                    {"chat_id": self.chat_id, "user_id": target_id, "only_if_banned": True},
                    timeout=15,
                )
                self._send_topic_notice(thread_id, f"👢 {t_mention} was kicked ({html.escape(reason)}).")
            else:
                self._send_topic_notice(thread_id, f"Kick failed: {html.escape(str(res.get('description')))}", auto_delete_s=20)
        elif raw_cmd == "/ban":
            reason = arg or "Banned by administrator"
            res = self.api.call(
                "banChatMember",
                {"chat_id": self.chat_id, "user_id": target_id, "revoke_messages": True},
                timeout=15,
            )
            if res.get("ok"):
                self.store.record_ban(
                    chat_id=self.chat_id,
                    user_id=target_id,
                    username=target.get("username"),
                    first_name=str(target.get("first_name") or "Member"),
                    reason=reason,
                )
                self._send_topic_notice(thread_id, f"🚫 {t_mention} has been permanently banned ({html.escape(reason)}).")
            else:
                self._send_topic_notice(thread_id, f"Ban failed: {html.escape(str(res.get('description')))}", auto_delete_s=20)
        return True

    def process_message(self, msg: dict[str, Any], *, is_edited: bool = False) -> None:
        chat = msg.get("chat") or {}
        if str(chat.get("id")) != self.chat_id:
            return

        if not is_edited and msg.get("new_chat_members"):
            self.handle_new_members(msg)
            return

        sender = msg.get("from")
        if not sender or sender.get("is_bot"):
            return

        raw_text = str(msg.get("text") or "").strip()
        if not is_edited and raw_text.startswith("/"):
            if self.handle_admin_command(msg, sender, raw_text):
                return

        sender_id = int(sender["id"])
        if self.is_admin(sender_id):
            return

        scannable = extract_message_scannable_text(msg)
        violation = self.rules.scan_text(scannable)
        if violation is None:
            return

        _, reason = violation
        mid = msg.get("message_id")
        if mid is not None:
            self.api.call(
                "deleteMessage",
                {"chat_id": self.chat_id, "message_id": int(mid)},
                timeout=15,
            )
        self.apply_strike(
            target_user=sender,
            reason=reason,
            thread_id=msg.get("message_thread_id"),
            source="edited" if is_edited else "auto",
        )

    def run_polling(self) -> int:
        offset = 0
        backoff = 2
        print(f"[BOT] Long-polling started for chat_id={self.chat_id} across all topics.")
        while not _STOP_EVENT.is_set():
            resp = self.api.call(
                "getUpdates",
                {
                    "offset": offset,
                    "timeout": 30,
                    "allowed_updates": ["message", "edited_message", "chat_member"],
                },
                timeout=40,
            )
            if not resp.get("ok"):
                print(f"[WARN] getUpdates error: {resp.get('description')}", file=sys.stderr)
                _STOP_EVENT.wait(backoff)
                backoff = min(backoff * 2, 30)
                continue
            backoff = 2
            for upd in resp.get("result") or []:
                offset = max(offset, int(upd["update_id"]) + 1)
                if "message" in upd:
                    self.process_message(upd["message"], is_edited=False)
                elif "edited_message" in upd:
                    self.process_message(upd["edited_message"], is_edited=True)
        print("[BOT] Stopped cleanly.")
        return 0


def _handle_signal(signum: int, _frame: Any) -> None:
    print(f"[BOT] Received signal {signum}, shutting down...")
    _STOP_EVENT.set()


def main() -> int:
    parser = argparse.ArgumentParser(description="YoMiTsu Community Welcome & 5-Strike Moderation Bot")
    parser.add_argument("--pin-guide", action="store_true", help="Post and pin the # General directory guide, then exit.")
    parser.add_argument("--check", action="store_true", help="Verify bot permissions and open invite link, then exit.")
    args = parser.parse_args()

    token = load_env_value("TELEGRAM_BOT_TOKEN")
    if not token:
        print("[ERROR] TELEGRAM_BOT_TOKEN is missing from environment or .env.", file=sys.stderr)
        return 1

    topics_cfg = load_topics_config()
    chat_override = load_env_value("TELEGRAM_CHAT_ID")
    if chat_override:
        topics_cfg["chat_id"] = chat_override

    rules = ModerationRules(RULES_FILE)
    store = StrikeStore(STRIKES_DB)
    api = TelegramApiClient(token)
    bot = YoMiTsuCommunityBot(api, topics_cfg, rules, store)

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    if not bot.verify_startup():
        return 1

    if args.check:
        return 0

    if args.pin_guide:
        return 0 if bot.post_and_pin_guide() else 1

    return bot.run_polling()


if __name__ == "__main__":
    raise SystemExit(main())
