#!/usr/bin/env bash
# Shared helpers for the Workstation Local Linux client.
# Source this file from setup.sh, test.sh, or connect.sh.
# It deliberately does not change the caller's shell options.

WS_BEGIN="# >>> Workstation Local >>>"
WS_END="# <<< Workstation Local <<<"
WS_DEFAULT_ALIAS="workstation-local"
WS_DEFAULT_USER="aiagent"
WS_DEFAULT_PORT="22"
WS_STATE_DIR="${XDG_CONFIG_HOME:-${HOME:-}/.config}/workstation-local"
WS_ALIAS_FILE="$WS_STATE_DIR/alias"
WS_EXCHANGE_DIR="${HOME:-}/Workstation-Local-Exchange"

ws_say()  { printf '\n==> %s\n' "$*"; }
ws_ok()   { printf '  [ok]   %s\n' "$*"; }
ws_warn() { printf '  [warn] %s\n' "$*"; }
ws_fail() { printf '  [fail] %s\n' "$*" >&2; }
ws_die()  { ws_fail "$*"; exit 1; }

ws_require_ssh() {
    command -v ssh >/dev/null 2>&1 || ws_die "OpenSSH client (ssh) is required."
    command -v ssh-keygen >/dev/null 2>&1 || ws_die "ssh-keygen is required."
}

ws_default_key() {
    printf '%s\n' "${HOME:-}/.ssh/workstation_local_agent"
}

ws_expand_home() {
    case "$1" in
        "~") printf '%s\n' "$HOME" ;;
        "~/"*) printf '%s\n' "$HOME/${1#\~/}" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

ws_alias_from_state() {
    if [ -n "${WORKSTATION_ALIAS:-}" ]; then
        printf '%s\n' "$WORKSTATION_ALIAS"
        return
    fi
    if [ -f "$WS_ALIAS_FILE" ]; then
        local saved
        saved=$(head -n 1 "$WS_ALIAS_FILE" 2>/dev/null || true)
        if [ -n "$saved" ]; then
            printf '%s\n' "$saved"
            return
        fi
    fi
    printf '%s\n' "$WS_DEFAULT_ALIAS"
}

ws_save_alias() {
    mkdir -p "$WS_STATE_DIR" || ws_die "Could not create $WS_STATE_DIR"
    printf '%s\n' "$1" > "$WS_ALIAS_FILE" || ws_die "Could not save $WS_ALIAS_FILE"
}

ws_config_file() {
    printf '%s\n' "${WS_SSH_CONFIG:-${HOME:-}/.ssh/config}"
}

ws_config_has_alias() {
    local alias="$1" config
    config=$(ws_config_file)
    [ -f "$config" ] || return 1
    awk -v a="$alias" '
        tolower($1) == "host" {
            for (i = 2; i <= NF; i++) {
                if ($i == a) { found = 1 }
            }
        }
        END { exit(found ? 0 : 1) }
    ' "$config"
}

ws_ssh_value() {
    local alias="$1" key="$2"
    if [ -n "${WS_SSH_CONFIG:-}" ]; then
        ssh -F "$WS_SSH_CONFIG" -G "$alias" 2>/dev/null |
            awk -v k="$key" 'tolower($1) == k { print $2; exit }'
    else
        ssh -G "$alias" 2>/dev/null |
            awk -v k="$key" 'tolower($1) == k { print $2; exit }'
    fi
}

# WS_SSH_CONFIG is only used by tests and unusual setups. When it is unset,
# OpenSSH keeps its normal system-wide and per-user configuration behavior.
ws_ssh() {
    if [ -n "${WS_SSH_CONFIG:-}" ]; then
        ssh -F "$WS_SSH_CONFIG" "$@"
    else
        ssh "$@"
    fi
}

ws_scp() {
    if [ -n "${WS_SSH_CONFIG:-}" ]; then
        scp -F "$WS_SSH_CONFIG" "$@"
    else
        scp "$@"
    fi
}

ws_ssh_timeout() {
    local seconds="$1"
    shift
    if command -v timeout >/dev/null 2>&1; then
        if [ -n "${WS_SSH_CONFIG:-}" ]; then
            timeout "$seconds" ssh -F "$WS_SSH_CONFIG" "$@"
        else
            timeout "$seconds" ssh "$@"
        fi
    elif command -v gtimeout >/dev/null 2>&1; then
        if [ -n "${WS_SSH_CONFIG:-}" ]; then
            gtimeout "$seconds" ssh -F "$WS_SSH_CONFIG" "$@"
        else
            gtimeout "$seconds" ssh "$@"
        fi
    else
        if [ -n "${WS_SSH_CONFIG:-}" ]; then
            ssh -F "$WS_SSH_CONFIG" "$@"
        else
            ssh "$@"
        fi
    fi
}

ws_key_mode() {
    local key="$1" mode
    if mode=$(stat -c '%a' "$key" 2>/dev/null); then
        printf '%s\n' "$mode"
        return
    fi
    if mode=$(stat -f '%Lp' "$key" 2>/dev/null); then
        printf '%s\n' "$mode"
        return
    fi
    printf 'unknown\n'
}

ws_key_permissions_ok() {
    local key="$1" mode
    mode=$(ws_key_mode "$key")
    case "$mode" in
        ''|*[!0-9]*) return 0 ;;
    esac
    [ $((mode % 100)) -eq 0 ]
}

ws_write_config_block() {
    local alias="$1" host="$2" user="$3" port="$4" key="$5"
    local config dir tmp stamp
    config=$(ws_config_file)
    dir=$(dirname "$config")

    mkdir -p "$dir" || ws_die "Could not create $dir"
    chmod 700 "$dir" 2>/dev/null || true

    if [ -f "$config" ]; then
        stamp=$(date +%Y%m%d-%H%M%S)
        cp "$config" "$config.backup-$stamp" || ws_die "Could not back up $config"
    fi

    tmp=$(mktemp) || ws_die "Could not create a temporary file."
    if [ -f "$config" ]; then
        awk -v b="$WS_BEGIN" -v e="$WS_END" '
            $0 == b { skip = 1; next }
            $0 == e { skip = 0; next }
            skip != 1 { print }
        ' "$config" > "$tmp"
    fi

    {
        printf '\n%s\n' "$WS_BEGIN"
        printf 'Host %s\n' "$alias"
        printf '    HostName %s\n' "$host"
        printf '    User %s\n' "$user"
        printf '    Port %s\n' "$port"
        printf '    IdentityFile "%s"\n' "$key"
        printf '    IdentitiesOnly yes\n'
        printf '    ServerAliveInterval 30\n'
        printf '    ServerAliveCountMax 3\n'
        printf '    TCPKeepAlive yes\n'
        printf '    StrictHostKeyChecking accept-new\n'
        printf '%s\n' "$WS_END"
    } >> "$tmp"

    mv "$tmp" "$config" || ws_die "Could not update $config"
    chmod 600 "$config" 2>/dev/null || true
}

ws_write_pairing_request() {
    local host="$1" user="$2" port="$3" key="$4" file tmp pub client
    [ -f "$key.pub" ] || ws_die "Public key not found: $key.pub"
    pub=$(cat "$key.pub") || ws_die "Could not read $key.pub"
    client=$(hostname 2>/dev/null || printf 'linux-client')

    mkdir -p "$WS_EXCHANGE_DIR" || ws_die "Could not create $WS_EXCHANGE_DIR"
    file="$WS_EXCHANGE_DIR/PAIR-REQUEST.txt"
    tmp="$file.tmp.$$"

    {
        printf 'WORKSTATION LOCAL - CLIENT PAIRING REQUEST\n'
        printf 'Client computer: %s\n' "$client"
        printf 'Target host:     %s\n' "$host"
        printf 'User:            %s\n' "$user"
        printf 'Port:            %s\n' "$port"
        printf 'Generated:       %s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
        printf '\n'
        printf '1. Copy this file to the host PC.\n'
        printf '2. On the host, run Host\\2-Pair-Client.cmd and select this file.\n'
        printf '3. Back on this computer, run test.sh.\n'
        printf '\nPublic key:\n%s\n' "$pub"
    } > "$tmp" || { rm -f "$tmp"; ws_die "Could not write $tmp"; }

    mv "$tmp" "$file" || { rm -f "$tmp"; ws_die "Could not create $file"; }
    printf '%s\n' "$file"
}

ws_print_public_key() {
    local key="$1"
    if [ ! -f "$key.pub" ]; then
        ws_warn "Public key not found: $key.pub"
        return 1
    fi
    printf '\n%s\n' '------------------------------------------------------------'
    cat "$key.pub"
    printf '%s\n' '------------------------------------------------------------'
}

ws_tcp_check() {
    local host="$1" port="$2"

    # Bash's /dev/tcp is available on Linux without extra packages. Pass the
    # host and port as positional parameters so they are never re-parsed as
    # shell code.
    if [ "$(uname -s 2>/dev/null)" = "Linux" ]; then
        if command -v timeout >/dev/null 2>&1; then
            timeout 3 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$host" "$port" >/dev/null 2>&1
            return $?
        fi
        (exec 3<>"/dev/tcp/$host/$port") >/dev/null 2>&1
        return $?
    fi

    if command -v nc >/dev/null 2>&1; then
        nc -z -w 3 "$host" "$port" >/dev/null 2>&1
        return $?
    fi
    return 2
}
