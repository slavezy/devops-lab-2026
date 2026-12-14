#!/usr/bin/env bash
set -uo pipefail
PASS=0; FAIL=0
check() {
    local desc="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        echo "  [OK] $desc"; PASS=$((PASS+1))
    else
        echo "  [FAIL] $desc (expected '$expected', got '$actual')"; FAIL=$((FAIL+1))
    fi
}
echo "Audit: $(hostname -f), $(date '+%F %R')"
echo '[1] SSH'
SSHD="$(sudo sshd -T)"
value() { awk -v key="$1" '$1==key {print $2}' <<<"$SSHD"; }
check 'Root login disabled' no "$(value permitrootlogin)"
check 'Password authentication disabled' no "$(value passwordauthentication)"
check 'SSH port is not 22' true "$([[ "$(value port)" != 22 && -n "$(value port)" ]] && echo true || echo false)"
check 'MaxAuthTries' 3 "$(value maxauthtries)"
echo '[2] Firewall'
check 'UFW active' active "$(sudo ufw status | awk '/^Status:/{print $2}')"
check 'Incoming policy deny' deny "$(sudo ufw status verbose | sed -n 's/^Default: \([^ ]*\) (incoming).*/\1/p')"
echo '[3] Accounts'
awk -F: '$3>=1000 && $3<65534 {printf "    %s (uid=%s)\n",$1,$3}' /etc/passwd
if [[ -f /etc/nginx/sites-available/devops-site ]]; then
    echo '[4] Nginx and TLS'
    check 'Nginx active' active "$(systemctl is-active nginx)"
    check 'Nginx configuration valid' yes "$(sudo nginx -t >/dev/null 2>&1 && echo yes || echo no)"
    check 'Site enabled' yes "$([[ -L /etc/nginx/sites-enabled/devops-site ]] && echo yes || echo no)"
    check 'No world-writable site files' '' "$(find /var/www/devops-site -perm -o+w -print)"
    check 'Private key permissions' 600 "$(sudo stat -c %a /etc/ssl/private/devops.key)"
    check 'Certificate valid for 30 days' yes "$(openssl x509 -checkend "${CERT_MIN_SECONDS:-2592000}" -noout -in /etc/ssl/certs/devops.crt >/dev/null 2>&1 && echo yes || echo no)"
fi
if [[ -f "$HOME/app/docker-compose.yml" ]]; then
    echo '[5] Docker Compose'
    compose=(docker compose --project-directory "$HOME/app")
    db="$(${compose[@]} ps -q db)"
    check 'PostgreSQL healthy' healthy "$(docker inspect -f '{{.State.Health.Status}}' "$db" 2>/dev/null)"
    check 'App bound to loopback' 127.0.0.1:5000 "$(${compose[@]} port app 5000)"
    check '.env permissions' 600 "$(stat -c %a "$HOME/app/.env")"
    check 'App ready' ok "$(curl -fsS --max-time 5 http://127.0.0.1:5000/health)"
    check 'Database not published' yes "$(docker inspect -f '{{json .HostConfig.PortBindings}}' "$db" | grep -Eq '^(null|\{\})$' && echo yes || echo no)"
fi
if [[ -f "$HOME/kr2/docker-compose.yml" ]]; then
    echo '[6] KR2 variant 2'
    kr=(docker compose --project-directory "$HOME/kr2")
    redis="$(${kr[@]} ps -q redis)"
    check 'Redis healthy' healthy "$(docker inspect -f '{{.State.Health.Status}}' "$redis" 2>/dev/null)"
    check 'KR2 bound to loopback' 127.0.0.1:8002 "$(${kr[@]} port app 8002)"
    check 'KR2 .env permissions' 600 "$(stat -c %a "$HOME/kr2/.env")"
    check 'KR2 certificate valid for 30 days' yes "$(openssl x509 -checkend 2592000 -noout -in /etc/ssl/certs/kr2.crt >/dev/null 2>&1 && echo yes || echo no)"
    check 'KR2 site enabled' yes "$([[ -L /etc/nginx/sites-enabled/kr2 ]] && echo yes || echo no)"
fi
echo "Passed: $PASS; failed: $FAIL"
[[ $FAIL -eq 0 ]]
