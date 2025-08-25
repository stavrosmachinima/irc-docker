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
    
    # Copy system config files if they don't exist in the mounted volume
    # These are version-specific files that shouldn't be customized
    SYSTEM_CONFIGS="modules.default.conf modules.optional.conf modules.sources.list operclass.default.conf rpc.modules.default.conf snomasks.default.conf"
    
    # We need to copy from a backup location since the mount overwrites the conf directory
    # First, let's check if we have these files elsewhere in the container
    BACKUP_CONF_DIR="/tmp/original_conf"
    
    echo "Checking for missing system config files..."
    for config in $SYSTEM_CONFIGS; do
        if [ ! -f "/home/unrealircd/unrealircd/conf/$config" ]; then
            # Try to find the file in the container's original installation
            if [ -f "$BACKUP_CONF_DIR/$config" ]; then
                echo "Copying system config: $config"
                cp "$BACKUP_CONF_DIR/$config" "/home/unrealircd/unrealircd/conf/$config"
                chown unrealircd:unrealircd "/home/unrealircd/unrealircd/conf/$config"
            else
                echo "WARNING: System config file $config not found in container backup"
            fi
        else
            echo "System config $config already exists"
        fi
    done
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
