#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
REMOTE="${DEPLOY_REMOTE:-devops}"
REMOTE_DIR="${DEPLOY_DIR:-/var/www/devops-site}"
SITE_URL="${DEPLOY_URL:-https://devops.local}"
CA_CERT="${DEPLOY_CA:-${HOME}/devops.crt}"
dry=()
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --dry-run ) ]]; then
    echo "Usage: $0 [--dry-run]" >&2; exit 1
fi
[[ $# -eq 0 ]] || dry=(--dry-run)
[[ -f "$ROOT/site/index.html" ]] || { echo "Missing site/index.html" >&2; exit 1; }
[[ -z "$(git -C "$ROOT" status --porcelain)" ]] || {
    echo "Commit changes before deploying" >&2; exit 1;
}
if ! rsync -avz --delete --chmod=D755,F644 "${dry[@]}" \
    -e "${DEPLOY_SSH:-ssh -o BatchMode=yes -o ConnectTimeout=5}" \
    "$ROOT/site/" "$REMOTE:$REMOTE_DIR/"; then
    echo "File delivery failed" >&2; exit 1
fi
[[ ${#dry[@]} -eq 0 ]] || exit 0
if ! curl --fail --silent --show-error --connect-timeout 5 --max-time 15 \
    --cacert "$CA_CERT" "$SITE_URL" >/dev/null; then
    echo "HTTPS verification failed" >&2; exit 1
fi
echo "Deployed $(git -C "$ROOT" rev-parse --short HEAD)"
