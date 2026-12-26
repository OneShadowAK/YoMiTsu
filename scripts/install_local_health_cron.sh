#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LINE="0 */12 * * * cd \"$REPO_DIR\" && /usr/bin/env bash -c 'set -a && source .env && set +a && python3 scripts/report_source_health.py' >> \"$REPO_DIR/source_health.log\" 2>&1"
(crontab -l 2>/dev/null | grep -v "report_source_health.py" || true; echo "$LINE") | crontab -
echo "Installed 12-hour cron entry for report_source_health.py"
