#!/usr/bin/env bash
# Local Workstation - Linux client setup.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$SCRIPT_DIR/_common.sh"

usage() {
    cat <<'EOF'
Usage: setup.sh [HOST] [options]

Creates a local SSH key, writes a managed Host block to ~/.ssh/config, and
writes a pairing request containing only the public key.

Options:
  --host HOST       Host PC name or IPv4 address
  --user USER       SSH user on the host (default: aiagent)
  --port PORT       SSH port (default: 22)
  --key PATH        Private key path (default: ~/.ssh/local_workstation_agent)
  --alias NAME      SSH alias (default: local-workstation)
  -h, --help        Show this help

Examples:
  ./setup.sh --host 192.168.1.50
  ./setup.sh 192.168.1.50 --key ~/.ssh/my_workstation_key
EOF
}

HOST=""
USER_NAME="${WORKSTATION_USER:-$WS_DEFAULT_USER}"
PORT="${WORKSTATION_PORT:-$WS_DEFAULT_PORT}"
KEY="${WORKSTATION_KEY:-$(ws_default_key)}"
ALIAS="${WORKSTATION_ALIAS:-$WS_DEFAULT_ALIAS}"

while [ $# -gt 0 ]; do
    case "$1" in
        --host)
            [ $# -ge 2 ] || ws_die "--host needs a value."
            HOST="$2"
            shift 2
            ;;
        --host=*)
            HOST="${1#*=}"
            shift
            ;;
        --user)
            [ $# -ge 2 ] || ws_die "--user needs a value."
            USER_NAME="$2"
            shift 2
            ;;
        --user=*)
            USER_NAME="${1#*=}"
            shift
            ;;
        --port)
            [ $# -ge 2 ] || ws_die "--port needs a value."
            PORT="$2"
            shift 2
            ;;
        --port=*)
            PORT="${1#*=}"
            shift
            ;;
        --key)
            [ $# -ge 2 ] || ws_die "--key needs a value."
            KEY="$2"
            shift 2
            ;;
        --key=*)
            KEY="${1#*=}"
            shift
            ;;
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
        -*)
            ws_die "Unknown option: $1"
            ;;
        *)
            if [ -z "$HOST" ]; then
                HOST="$1"
                shift
            else
                ws_die "Unexpected argument: $1"
            fi
            ;;
    esac
done

[ -n "${HOME:-}" ] || ws_die "HOME is not set."
ws_require_ssh

# Keep the generated private key, config, and pairing request private by
# default. The public key is made readable explicitly below.
umask 077

HOST=$(printf '%s' "$HOST" | tr -d '[:space:]')
if [ -z "$HOST" ] && [ -t 0 ]; then
    printf 'Host PC name or IP address: '
    read -r HOST
    HOST=$(printf '%s' "$HOST" | tr -d '[:space:]')
fi
[ -n "$HOST" ] || ws_die "A host is required. Use --host <name-or-ip>."

case "$PORT" in
    ''|*[!0-9]*) ws_die "Port must be a number." ;;
esac
[ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || ws_die "Port must be between 1 and 65535."
[ -n "$USER_NAME" ] || ws_die "User cannot be empty."
[ -n "$ALIAS" ] || ws_die "Alias cannot be empty."
case "$USER_NAME" in
    *[!A-Za-z0-9._-]*) ws_die "User contains invalid characters: $USER_NAME" ;;
esac
case "$ALIAS" in
    *[!A-Za-z0-9._-]*) ws_die "Alias contains invalid characters: $ALIAS" ;;
esac

KEY=$(ws_expand_home "$KEY")
KEY_DIR=$(dirname "$KEY")
mkdir -p "$KEY_DIR" || ws_die "Could not create $KEY_DIR"
chmod 700 "$KEY_DIR" 2>/dev/null || true

ws_say 'SSH key'
if [ ! -f "$KEY" ]; then
    if ! ssh-keygen -t ed25519 -a 100 -f "$KEY" -C "$USER_NAME@local-workstation" -N "" -q; then
        ws_die "Key generation failed."
    fi
    ws_ok "Generated a new ed25519 key: $KEY"
else
    ws_ok "Using the existing key: $KEY"
fi

if [ ! -f "$KEY.pub" ]; then
    if ! ssh-keygen -y -f "$KEY" < /dev/null > "$KEY.pub" 2>/dev/null; then
        ws_die "The public key is missing and could not be derived from $KEY."
    fi
fi
chmod 600 "$KEY" 2>/dev/null || true
chmod 644 "$KEY.pub" 2>/dev/null || true
if ! ws_key_permissions_ok "$KEY"; then
    ws_warn "Key mode is $(ws_key_mode "$KEY"). Run: chmod 600 \"$KEY\""
fi

ws_say 'SSH client configuration'
ws_write_config_block "$ALIAS" "$HOST" "$USER_NAME" "$PORT" "$KEY"
ws_ok "Host '$ALIAS' now points to $HOST as $USER_NAME."
ws_ok "Config file: $(ws_config_file)"
ws_save_alias "$ALIAS"
ws_ok "Saved alias: $WS_ALIAS_FILE"

ws_say 'Pairing request'
PAIR_FILE=$(ws_write_pairing_request "$HOST" "$USER_NAME" "$PORT" "$KEY")
ws_ok "Pairing file: $PAIR_FILE"

printf '\nNext:\n'
printf '  1. Copy that file to the Windows host.\n'
printf '  2. On the host, run Host\\2-Pair-Client.cmd and select it.\n'
printf '  3. Back here, run %s/test.sh\n' "$SCRIPT_DIR"

ws_say 'Checking the host'
if ws_ssh_timeout 20 -o BatchMode=yes -o ConnectTimeout=8 "$ALIAS" "hostname; whoami" 2>/dev/null; then
    ws_ok "SSH login already works."
else
    ws_warn "The key is not authorized yet. That is expected before pairing."
fi

printf '\nPublic key:\n'
ws_print_public_key "$KEY" || true
printf '\n'
