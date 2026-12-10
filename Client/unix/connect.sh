#!/usr/bin/env bash
# Workstation Local - Linux client menu.
set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$SCRIPT_DIR/_common.sh"

usage() {
    cat <<'EOF'
Usage: connect.sh [options]

Opens a small menu for an SSH shell, remote command, file copy, link test, and
public-key display.

Options:
  --alias NAME      SSH alias to use (default: saved alias or workstation-local)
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

if ! ws_config_has_alias "$ALIAS"; then
    ws_warn "Host '$ALIAS' is not configured yet. Run $SCRIPT_DIR/setup.sh --host <address> first."
fi

HOST=$(ws_ssh_value "$ALIAS" hostname)
USER_NAME=$(ws_ssh_value "$ALIAS" user)
PORT=$(ws_ssh_value "$ALIAS" port)
KEY=$(ws_ssh_value "$ALIAS" identityfile)
[ -n "$USER_NAME" ] || USER_NAME="$WS_DEFAULT_USER"
[ -n "$PORT" ] || PORT="$WS_DEFAULT_PORT"
KEY=${KEY:-$(ws_default_key)}

pause() {
    printf '\nPress Enter to continue...'
    read -r _ || true
}

show_menu() {
    printf '\n============================================================\n'
    printf ' Workstation Local - Linux client\n'
    printf ' Target: %s as %s (Host %s)\n' "${HOST:-$ALIAS}" "$USER_NAME" "$ALIAS"
    printf '============================================================\n'
    printf '  1  Open an SSH shell\n'
    printf '  2  Run a remote command\n'
    printf '  3  Copy a file TO the host\n'
    printf '  4  Copy a file FROM the host\n'
    printf '  5  Test the connection\n'
    printf '  6  Show this computer'\''s public key\n'
    printf '  0  Exit\n\n'
}

while :; do
    show_menu
    printf 'Choose: '
    read -r choice || exit 0

    case "$choice" in
        1)
            ws_ssh "$ALIAS"
            pause
            ;;
        2)
            printf 'Remote command: '
            read -r command || { pause; continue; }
            if [ -n "$command" ]; then
                ws_ssh "$ALIAS" "$command"
            fi
            pause
            ;;
        3)
            printf 'Local file path: '
            read -r local_path || { pause; continue; }
            if [ -n "$local_path" ] && [ -f "$local_path" ]; then
                ws_scp "$local_path" "$ALIAS:C:/Users/aiagent/workspace/"
            else
                ws_warn 'That local file was not found.'
            fi
            pause
            ;;
        4)
            printf 'File name in the remote workspace: '
            read -r remote_name || { pause; continue; }
            printf 'Save to folder [%s/Downloads]: ' "$HOME"
            read -r destination || true
            [ -n "$destination" ] || destination="$HOME/Downloads"
            if [ -n "$remote_name" ]; then
                mkdir -p "$destination"
                ws_scp "$ALIAS:C:/Users/aiagent/workspace/$remote_name" "$destination"
            fi
            pause
            ;;
        5)
            bash "$SCRIPT_DIR/test.sh" --alias "$ALIAS"
            pause
            ;;
        6)
            if ws_print_public_key "$KEY"; then
                pair_file=''
                if [ -n "$HOST" ] && [ "$HOST" != "$ALIAS" ]; then
                    pair_file=$(ws_write_pairing_request "$HOST" "$USER_NAME" "$PORT" "$KEY" 2>/dev/null) || true
                fi
                if [ -n "$pair_file" ]; then
                    printf 'Pairing file: %s\n' "$pair_file"
                else
                    printf 'Pairing folder: %s\n' "$WS_EXCHANGE_DIR"
                fi
                printf 'On the host, run Host\\2-Pair-Client.cmd and select it.\n'
            fi
            pause
            ;;
        0|'')
            exit 0
            ;;
        *)
            ws_warn 'Choose a number from the menu.'
            pause
            ;;
    esac
done
