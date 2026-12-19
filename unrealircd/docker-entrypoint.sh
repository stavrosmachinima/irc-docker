#!/bin/bash
set -e

# Enable debug mode if requested
if [ "${DEBUG:-0}" = "1" ]; then
    set -x
    echo "=== DEBUG MODE ENABLED ==="
fi

USER_ID=${PUID:-1000}
GROUP_ID=${PGID:-1000}
echo "Setting up user mapping: UID=$USER_ID, GID=$GROUP_ID"

groupmod -g "$GROUP_ID" unrealircd 2>/dev/null || true
usermod -u "$USER_ID" -g "$GROUP_ID" unrealircd 2>/dev/null || true

chown -R unrealircd:unrealircd /home/unrealircd/unrealircd/logs /home/unrealircd/unrealircd/data
if [ -d "/home/unrealircd/unrealircd/conf" ]; then
    chown -R unrealircd:unrealircd /home/unrealircd/unrealircd/conf
    
    # The mount hides the image's stock config (help, aliases, modules, ...), so copy in
    # every stock file the volume lacks; -n never overwrites the user's own files.
    echo "Copying missing stock config files..."
    cp -rn /tmp/original_conf/. /home/unrealircd/unrealircd/conf/

    # Each deployment gets its own TLS key, never one shipped in the repo or image.
    TLS_DIR=/home/unrealircd/unrealircd/conf/tls
    mkdir -p "$TLS_DIR"
    if [ ! -f "$TLS_DIR/server.key.pem" ]; then
        echo "Generating a self-signed TLS certificate..."
        openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 3650 \
            -subj "/CN=${IRC_HOSTNAME:-localhost}" \
            -keyout "$TLS_DIR/server.key.pem" -out "$TLS_DIR/server.cert.pem"
        chmod 600 "$TLS_DIR/server.key.pem"
    fi
    chown -R unrealircd:unrealircd /home/unrealircd/unrealircd/conf
fi

if [ ! -f "/home/unrealircd/unrealircd/conf/unrealircd.conf" ]; then
    echo "ERROR: No configuration file found at /home/unrealircd/unrealircd/conf/unrealircd.conf"
    exit 1
fi

# Find UnrealIRCd wrapper script
UNREALIRCD_BIN="/home/unrealircd/unrealircd/unrealircd"

if [ ! -f "$UNREALIRCD_BIN" ] || [ ! -x "$UNREALIRCD_BIN" ]; then
    echo "ERROR: Could not find UnrealIRCd at $UNREALIRCD_BIN"
    exit 1
fi

echo "Found UnrealIRCd at: $UNREALIRCD_BIN"

# Change to UnrealIRCd directory
echo "Changing to UnrealIRCd directory: /home/unrealircd/unrealircd"
cd /home/unrealircd/unrealircd

# Helpful debug info (harmless)
echo "Binary file info:"
ls -l "$UNREALIRCD_BIN" || true
file "$UNREALIRCD_BIN" || true

echo "Current working directory: $(pwd)"
echo "Args passed to entrypoint: $*"

# Try a sanity `version` test if DEBUG=1 (non-fatal)
if [ "${DEBUG:-0}" = "1" ]; then
    echo "Sanity-check: running '${UNREALIRCD_BIN} version' (output follows)"
    "$UNREALIRCD_BIN" version || true
fi

# Drop privileges and exec the binary
if [ "$(id -u)" = '0' ]; then
    echo "Dropping privileges and exec as 'unrealircd': $UNREALIRCD_BIN $*"
    # For containers, we need to handle the start command differently
    if [ "$1" = "start" ]; then
        # Start UnrealIRCd and then monitor it
        if command -v runuser >/dev/null 2>&1; then
            runuser -u unrealircd -- "$UNREALIRCD_BIN" "$@"
        else
            su-exec unrealircd "$UNREALIRCD_BIN" "$@"
        fi
        
        # Monitor the UnrealIRCd process to keep container running
        echo "UnrealIRCd started, monitoring process..."
        while true; do
            if ! pgrep -f "unrealircd" > /dev/null; then
                echo "UnrealIRCd process died, exiting container"
                exit 1
            fi
            sleep 10
        done
    else
        # For other commands, run normally
        if command -v runuser >/dev/null 2>&1; then
            exec runuser -u unrealircd -- "$UNREALIRCD_BIN" "$@"
        else
            exec su-exec unrealircd "$UNREALIRCD_BIN" "$@"
        fi
    fi
fi

echo "Executing as current user: $UNREALIRCD_BIN $*"
if [ "$1" = "start" ]; then
    "$UNREALIRCD_BIN" "$@"
    # Monitor the UnrealIRCd process to keep container running
    echo "UnrealIRCd started, monitoring process..."
    while true; do
        if ! pgrep -f "unrealircd" > /dev/null; then
            echo "UnrealIRCd process died, exiting container"
            exit 1
        fi
        sleep 10
    done
else
    exec "$UNREALIRCD_BIN" "$@"
fi
