#!/bin/sh
# RAX3000Z Toolkit (ZXW firmware)
# Tested on CMCC RAX3000Z / RAX3000-ZXW.ZD.03 / HV4.0.0
#
# Run this inside the router as root (via Telnet).
# It enables a root FTP server and disables cloud/OTA components.
# Read README.md first. Use on devices you own or are authorized to manage.

set -u

FTP_USER="${FTP_USER:-root}"
FTP_PASS="${FTP_PASS:-root}"
FTP_WAN="${FTP_WAN:-1}"
FTP_LAN="${FTP_LAN:-1}"
CLEAR_CREDENTIALS="${CLEAR_CREDENTIALS:-1}"
FORCE="${FORCE:-0}"
BACKUP_DIR="${BACKUP_DIR:-/userconfig/rax3000z_backup}"
REAPPLY="/userconfig/rax3000z_reapply.sh"
DO_REBOOT=0
DO_RESTORE=0

usage() {
cat <<'EOF'
RAX3000Z Toolkit (CMCC RAX3000Z, ZTE ZXW firmware)

Usage:
  sh install.sh [--reboot] [--restore] [--help]

Options:
  --reboot    Reboot after applying (or after --restore).
  --restore   Restore /userconfig/rax3000z_backup and remove fota_close.
  --help      Show this help.

Environment:
  FTP_USER            FTP username (default: root)
  FTP_PASS            FTP password (default: root)
  FTP_WAN             1=FTP allowed on WAN, 0=LAN only (default: 1)
  FTP_LAN             1=FTP allowed on LAN (default: 1)
  CLEAR_CREDENTIALS   1=clear AHSAP cloud tokens, 0=keep (default: 1)
  FORCE               1=skip firmware check (default: 0)
  BACKUP_DIR          backup directory (default: /userconfig/rax3000z_backup)

After reboot Telnet is disabled on non-test region codes. Open
http://<router>/ch/telnet.html (or use the RPC in README) to enable it,
then run:
  sh /userconfig/rax3000z_reapply.sh
EOF
}

for arg in "$@"; do
    case "$arg" in
        --reboot) DO_REBOOT=1 ;;
        --restore) DO_RESTORE=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "ERROR: unknown option: $arg" >&2; usage; exit 1 ;;
    esac
done

if [ "$(id -u 2>/dev/null)" != "0" ]; then
    echo "ERROR: run this as root (uid 0), inside the router." >&2
    exit 1
fi

for cmd in sidbg mount awk grep cut cat cp mkdir touch sync ps killall; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: required command not found: $cmd" >&2
        exit 1
    fi
done

MODEL="$(grep '^CMS_MODEL_ID=' /etc/device_info 2>/dev/null | cut -d= -f2-)"
SOFT="$(grep '^CMS_SOFT_VERSION=' /etc/device_info 2>/dev/null | cut -d= -f2-)"
echo "Detected: ${MODEL:-unknown} / ${SOFT:-unknown}"

if [ "$FORCE" != "1" ]; then
    case "$SOFT" in
        RAX3000-ZXW.*) ;;
        *)
            echo "ERROR: unsupported firmware. Expected RAX3000-ZXW.*." >&2
            echo "Set FORCE=1 only if you are sure this script applies to your device." >&2
            exit 1
            ;;
    esac
fi

if [ "$DO_RESTORE" = "1" ]; then
    if [ ! -f "$BACKUP_DIR/db_user_cfg.xml" ]; then
        echo "ERROR: backup not found: $BACKUP_DIR/db_user_cfg.xml" >&2
        exit 1
    fi
    echo "Restoring from $BACKUP_DIR ..."
    cp -f "$BACKUP_DIR/db_user_cfg.xml" /userconfig/cfg/db_user_cfg.xml || exit 1
    if [ -f "$BACKUP_DIR/ahsap_cfg" ]; then
        cp -f "$BACKUP_DIR/ahsap_cfg" /userconfig/ahsap_cfg || exit 1
    fi
    rm -f /versionbackup/fota_close
    sync
    echo "Restore complete. Reboot required."
    if [ "$DO_REBOOT" = "1" ]; then
        sync
        sleep 2
        reboot
    fi
    exit 0
fi

case "$FTP_WAN" in 0|1) ;; *) echo "ERROR: FTP_WAN must be 0 or 1." >&2; exit 1 ;; esac
case "$FTP_LAN" in 0|1) ;; *) echo "ERROR: FTP_LAN must be 0 or 1." >&2; exit 1 ;; esac

if [ -z "$FTP_USER" ] || [ -z "$FTP_PASS" ]; then
    echo "ERROR: FTP_USER and FTP_PASS must not be empty." >&2
    exit 1
fi

if [ "$FTP_PASS" = "root" ]; then
    echo "WARNING: FTP password is 'root'. Set FTP_PASS to a strong password!"
fi
if [ "$FTP_WAN" = "1" ]; then
    echo "WARNING: FTP will be available on the WAN side too. Use FTP_WAN=0 for LAN only."
fi

# ---- backup ------------------------------------------------------------
if [ -f "$BACKUP_DIR/db_user_cfg.xml" ]; then
    echo "Backup already exists: $BACKUP_DIR (not overwriting)"
    if [ -f /userconfig/ahsap_cfg ] && [ ! -f "$BACKUP_DIR/ahsap_cfg" ]; then
        cp -f /userconfig/ahsap_cfg "$BACKUP_DIR/ahsap_cfg" || exit 1
    fi
else
    echo "Backing up original config to $BACKUP_DIR ..."
    mkdir -p "$BACKUP_DIR" || { echo "ERROR: cannot create backup dir." >&2; exit 1; }
    cp -f /userconfig/cfg/db_user_cfg.xml "$BACKUP_DIR/db_user_cfg.xml" || {
        echo "ERROR: cannot back up db_user_cfg.xml." >&2
        exit 1
    }
    if [ -f /userconfig/ahsap_cfg ]; then
        cp -f /userconfig/ahsap_cfg "$BACKUP_DIR/ahsap_cfg" || exit 1
    fi
    if [ -f /userconfig/flag_type ]; then
        cp -f /userconfig/flag_type "$BACKUP_DIR/flag_type" || true
    fi
fi

# ---- generate reapply script ------------------------------------------
cat > "$REAPPLY" <<'REAPPLY_EOF'
#!/bin/sh
# Re-apply runtime cloud plugin disable after reboot.
# Stock firmware re-creates these processes on boot.
PLUGIN_DIR=""
for d in /bin/network_220 /bin/network_212 /bin/network_210 /bin/network_163 /bin/network_160 /bin/network_151; do
    if [ -e "$d/managePlugin" ] || [ -e "$d/dpiPlugin" ]; then
        PLUGIN_DIR="$d"
        break
    fi
done
if [ -z "$PLUGIN_DIR" ]; then
    for d in /bin/network_*; do
        if [ -e "$d/managePlugin" ]; then
            PLUGIN_DIR="$d"
            break
        fi
    done
fi
if [ -z "$PLUGIN_DIR" ]; then
    echo "ERROR: network plugin directory not found." >&2
    exit 1
fi

EMPTY=/tmp/empty
touch "$EMPTY" || exit 1
for f in "$PLUGIN_DIR/managePlugin" "$PLUGIN_DIR/dpiPlugin" /usr/bin/vasdocker_monitor.sh /bin/fota; do
    [ -e "$f" ] || continue
    if ! grep -F -q " $f " /proc/mounts; then
        mount --bind "$EMPTY" "$f" || echo "WARNING: bind mount failed: $f" >&2
    fi
done

killall -9 managePlugin 2>/dev/null
killall -9 dpiPlugin 2>/dev/null
killall -9 vasdocker 2>/dev/null
for p in $(ps | grep -e '/usr/bin/vasdocker_monitor.sh' | grep -v grep | awk '{print $1}'); do
    kill -9 "$p" 2>/dev/null
done
sleep 1
if ps | grep -F "$PLUGIN_DIR/managePlugin" | grep -v grep >/dev/null; then
    echo "WARNING: managePlugin is still running; check bind mounts." >&2
fi
echo "cloud plugin disabled"
REAPPLY_EOF
chmod 755 "$REAPPLY" || exit 1

# ---- stop cloud plugin at runtime -------------------------------------
echo "Disabling cloud plugin (runtime) ..."
if ! sh "$REAPPLY"; then
    echo "ERROR: failed to disable cloud plugin." >&2
    exit 1
fi

# ---- clear AHSAP cloud tokens -----------------------------------------
set_ahsap_value() {
    item="$1"
    newval="$2"
    file="$3"
    [ -f "$file" ] || return 0
    if ! grep -F -q "\"$item\"" "$file"; then
        echo "  skip $item (not found)"
        return 0
    fi
    if ! awk -v item="$item" -v newval="$newval" '
        BEGIN { want = 0 }
        {
            if ($0 ~ ("\"item\"[ \t]*:[ \t]*\"" item "\"")) {
                want = 1
            }
            if (want && $0 ~ /"value"[ \t]*:/) {
                match($0, /^[ \t]*"value"[ \t]*:[ \t]*/)
                prefix = substr($0, 1, RLENGTH)
                print prefix "\"" newval "\""
                want = 0
                next
            }
            print
        }
    ' "$file" > "$file.tmp"; then
        rm -f "$file.tmp"
        return 1
    fi
    mv -f "$file.tmp" "$file" || return 1
    chmod 666 "$file" 2>/dev/null || true
    echo "  cleared $item"
}

if [ "$CLEAR_CREDENTIALS" = "1" ]; then
    if [ -f /userconfig/ahsap_cfg ]; then
        echo "Clearing AHSAP cloud credentials ..."
        set_ahsap_value "pd_plgInfo" "{}" /userconfig/ahsap_cfg || exit 1
        set_ahsap_value "ifa_deviceToken" "" /userconfig/ahsap_cfg || exit 1
        set_ahsap_value "if5_token" "{}" /userconfig/ahsap_cfg || exit 1
        set_ahsap_value "if5_workkey" "" /userconfig/ahsap_cfg || exit 1
        sync
    fi
else
    echo "Keeping AHSAP credentials (CLEAR_CREDENTIALS=$CLEAR_CREDENTIALS)."
fi

# ---- FTP ---------------------------------------------------------------
echo "Configuring FTP ..."
sidbg 1 DB set FTPServerCfg 0 FtpEnable 1 >/dev/null
sidbg 1 DB set FTPServerCfg 0 FtpWanEnable "$FTP_WAN" >/dev/null
sidbg 1 DB set FTPServerCfg 0 FtpLanEnable "$FTP_LAN" >/dev/null
sidbg 1 DB set FTPServerCfg 0 FtpAnon 0 >/dev/null
sidbg 1 DB set FTPUser 0 Username "$FTP_USER" >/dev/null
sidbg 1 DB set FTPUser 0 Password "$FTP_PASS" >/dev/null
sidbg 1 DB set FTPUser 0 LanUsername "$FTP_USER" >/dev/null
sidbg 1 DB set FTPUser 0 LanPassword "$FTP_PASS" >/dev/null
sidbg 1 DB set FTPUser 0 Location / >/dev/null

# ---- clear province platform IPs --------------------------------------
echo "Clearing province platform IPs ..."
sidbg 1 DB set NetWorkingDevInfo 0 PlatIP "" >/dev/null
sidbg 1 DB set NetWorkingDevInfo 0 TcpPlatIP "" >/dev/null

if ! sidbg 1 DB save >/dev/null; then
    echo "ERROR: sidbg DB save failed." >&2
    exit 1
fi

if ! sidbg 1 DB p FTPServerCfg | grep -F -q '<DM name="FtpEnable" val="1"'; then
    echo "ERROR: FTP enable verification failed." >&2
    exit 1
fi
if ! sidbg 1 DB p NetWorkingDevInfo | grep -F -q '<DM name="PlatIP" val=""'; then
    echo "WARNING: PlatIP verification failed." >&2
fi
if ! sidbg 1 DB p NetWorkingDevInfo | grep -F -q '<DM name="TcpPlatIP" val=""'; then
    echo "WARNING: TcpPlatIP verification failed." >&2
fi

# ---- persistent OTA disable -------------------------------------------
touch /versionbackup/fota_close || true
sync

# ---- summary ----------------------------------------------------------
echo
echo "=== Done ==="
echo "FTP enabled: user=$FTP_USER, password=$FTP_PASS, root=/"
echo "FTP address: LAN 192.168.10.1:21 (or your router LAN IP)"
if [ "$FTP_WAN" = "1" ]; then
    echo "FTP also on WAN: <router WAN IP>:21"
fi
echo "Cloud plugin: disabled now via bind mounts"
echo "AHSAP credentials: $([ "$CLEAR_CREDENTIALS" = "1" ] && echo cleared || echo kept)"
echo "Province platform IPs: cleared"
echo "OTA: disabled via /versionbackup/fota_close (survives reboot)"
echo "Backup: $BACKUP_DIR"
echo "Reapply script: $REAPPLY"
echo
echo "Reboot is required for FTP to listen."
if [ "$DO_REBOOT" = "1" ]; then
    echo "Rebooting ..."
    sync
    sleep 2
    reboot
else
    echo "Run 'reboot' when ready."
    echo "After reboot Telnet is off. Re-enable it with /ch/telnet.html, then:"
    echo "  sh $REAPPLY"
fi
