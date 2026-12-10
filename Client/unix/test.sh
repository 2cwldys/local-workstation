#!/usr/bin/env bash
# Workstation Local - Linux client link test.
set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$SCRIPT_DIR/_common.sh"

usage() {
    cat <<'EOF'
Usage: test.sh [options]

Checks the managed SSH config, private key, TCP port, key login, and the
remote workspace.

Options:
  --alias NAME      SSH alias to test (default: saved alias or workstation-local)
  -h, --help        Show this help
EOF
}

ALIAS=""
while [ $# -gt 0 ]; do
    case "$1" in
        --alias)
            [ $# -ge 2 ] || ws_die "--alias needs a value."
            ALIAS="$2"
            shift 2
            ;;
        --alias=*)
            ALIAS="${1#*=}"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            ws_die "Unknown option: $1"
            ;;
    esac
done

[ -n "${HOME:-}" ] || ws_die "HOME is not set."
ws_require_ssh
ALIAS=${ALIAS:-$(ws_alias_from_state)}

pass=0
warn=0
fail=0

row() {
    printf '%-16s %-5s %s\n' "$1" "$2" "$3"
}
add_pass() { pass=$((pass + 1)); row "$1" PASS "$2"; }
add_warn() { warn=$((warn + 1)); row "$1" WARN "$2"; }
add_fail() { fail=$((fail + 1)); row "$1" FAIL "$2"; }

ws_say 'Testing the link'

config_ok=0
if ws_config_has_alias "$ALIAS"; then
    config_ok=1
    add_pass 'SSH config' "Host $ALIAS is configured"
else
    add_fail 'SSH config' "Host $ALIAS is not in $(ws_config_file); run setup.sh"
fi

HOST=""
USER_NAME="$WS_DEFAULT_USER"
PORT="$WS_DEFAULT_PORT"
KEY=""
if [ "$config_ok" -eq 1 ]; then
    HOST=$(ws_ssh_value "$ALIAS" hostname)
    USER_NAME=$(ws_ssh_value "$ALIAS" user)
    PORT=$(ws_ssh_value "$ALIAS" port)
    KEY=$(ws_ssh_value "$ALIAS" identityfile)
    [ -n "$USER_NAME" ] || USER_NAME="$WS_DEFAULT_USER"
    [ -n "$PORT" ] || PORT="$WS_DEFAULT_PORT"
fi

if [ -n "$HOST" ] && [ "$HOST" != "$ALIAS" ]; then
    add_pass 'Target' "$HOST:$PORT as $USER_NAME"
else
    add_fail 'Target' "Could not read HostName for $ALIAS"
fi

if [ -z "$KEY" ]; then
    add_fail 'Private key' "No managed key; run setup.sh"
elif [ -f "$KEY" ]; then
    add_pass 'Private key' "$KEY"
    if ws_key_permissions_ok "$KEY"; then
        add_pass 'Key permissions' "$(ws_key_mode "$KEY")"
    else
        add_fail 'Key permissions' "$(ws_key_mode "$KEY"); run: chmod 600 \"$KEY\""
    fi
else
    add_fail 'Private key' "Missing: $KEY"
fi

if [ -n "$HOST" ] && [ "$HOST" != "$ALIAS" ]; then
    ws_tcp_check "$HOST" "$PORT"
    tcp_status=$?
    if [ "$tcp_status" -eq 0 ]; then
        add_pass 'TCP port' "$HOST:$PORT is open"
    elif [ "$tcp_status" -eq 2 ]; then
        add_warn 'TCP port' 'No nc/timeout available; the SSH test will decide'
    else
        add_fail 'TCP port' "$HOST:$PORT is not reachable"
    fi
else
    add_fail 'TCP port' 'No target'
fi

ssh_ok=0
if [ -n "$HOST" ] && [ "$HOST" != "$ALIAS" ]; then
    out=$(mktemp) || ws_die 'Could not create a temporary file.'
    err=$(mktemp) || ws_die 'Could not create a temporary file.'

    ws_ssh_timeout 20 -o BatchMode=yes -o ConnectTimeout=8 "$ALIAS" \
        "hostname; whoami" > "$out" 2> "$err"
    login_status=$?

    if [ "$login_status" -eq 0 ]; then
        ssh_ok=1
        detail=$(tr '\n' ' ' < "$out" | tr -s ' ' | sed 's/^ //; s/ $//')
        add_pass 'SSH key login' "${detail:-connected}"
    elif [ "$login_status" -eq 124 ]; then
        add_fail 'SSH key login' 'Timed out after 20 seconds'
    else
        detail=$(head -n 1 "$err" 2>/dev/null | tr -d '\r' || true)
        if [ -z "$detail" ]; then
            detail='Key not authorized, or the host refused the login'
        fi
        add_fail 'SSH key login' "$detail"
    fi
    rm -f "$out" "$err"
fi

if [ "$ssh_ok" -eq 1 ]; then
    if ws_ssh_timeout 20 -o BatchMode=yes -o ConnectTimeout=8 "$ALIAS" \
        "Test-Path C:/Users/aiagent/workspace" 2>/dev/null | grep -qi 'true'; then
        add_pass 'Remote workspace' 'C:\Users\aiagent\workspace'
    else
        add_warn 'Remote workspace' 'Could not confirm C:\Users\aiagent\workspace'
    fi
fi

printf '\nSummary: %d pass, %d warn, %d fail\n' "$pass" "$warn" "$fail"

if [ "$fail" -gt 0 ]; then
    printf '\nFix the FAIL items, then run this test again.\n'
    if [ "$ssh_ok" -ne 1 ]; then
        printf 'If pairing is new, run Host\\2-Pair-Client.cmd on the host first.\n'
    fi
    exit 1
fi

printf '\nThe link is ready. Run connect.sh to work on the host.\n'
