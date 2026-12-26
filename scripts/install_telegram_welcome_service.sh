#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVICE_DIR="${HOME}/.config/systemd/user"
SERVICE_PATH="${SERVICE_DIR}/yomitsu-telegram-welcome.service"
PYTHON_BIN="$(command -v python3)"

mkdir -p "${SERVICE_DIR}" "${REPO_DIR}/.cache"

cat <<EOF > "${SERVICE_PATH}"
[Unit]
Description=YoMiTsu Community Welcome & 5-Strike Moderation Bot
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${REPO_DIR}
ExecStart=${PYTHON_BIN} ${REPO_DIR}/scripts/telegram_welcome_bot.py
Restart=always
RestartSec=5
Environment=PYTHONUNBUFFERED=1

[Install]
WantedBy=default.target
EOF

chmod +x "${REPO_DIR}/scripts/telegram_welcome_bot.py"
systemctl --user daemon-reload
systemctl --user enable --now yomitsu-telegram-welcome.service
systemctl --user --no-pager --full status yomitsu-telegram-welcome.service | head -n 18
