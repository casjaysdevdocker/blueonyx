#!/usr/bin/env bash
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
##@Version           :  202612301505-git
# @@Author           :  CasjaysDev
# @@Contact          :  CasjaysDev <docker-admin@casjaysdev.pro>
# @@License          :  MIT
# @@ReadME           :  BlueOnyx 5212R installation for Docker/systemd
# @@Copyright        :  Copyright 2026 CasjaysDev
# @@Created          :  Sun Feb 02 03:41:00 PM EST 2026
# @@File             :  05-custom.sh
# @@Description      :  Install and configure BlueOnyx 5212R control panel
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# shellcheck shell=bash
# shellcheck disable=SC2016
# shellcheck disable=SC2031
# shellcheck disable=SC2120
# shellcheck disable=SC2155
# shellcheck disable=SC2199
# shellcheck disable=SC2317,SC2329
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Set bash options
set -o pipefail
__is_true() {
  local value="${1:-}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  case "${value,,}" in
  1|y|t|yes|true|on|ok|okay|enable|enabled|yep|yup|yeah|ja|aye|si|oui|da|hai|affirmative|accept|allow|grant|agree|approve|confirm|permit|include|active|sure|totally|always) return 0 ;;
  *) return 1 ;;
  esac
}
__is_false() {
  local value="${1:-}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  case "${value,,}" in
  0|n|f|no|false|off|disable|disabled|nope|nah|nay|nee|nix|nein|non|niet|iie|lie|negative|reject|block|revoke|deny|disagree|decline|cancel|forbid|exclude|inactive|noway|never|none) return 0 ;;
  *) return 1 ;;
  esac
}
if __is_true "$DEBUGGER"; then
  echo "Enabling debugging"
  set -x"$DEBUGGER_OPTIONS"
fi
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Set env variables
exitCode=0
BLUEONYX_VERSION="${BLUEONYX_VERSION:-5212R}"
BLUEONYX_HOSTNAME="${BLUEONYX_HOSTNAME:-blueonyx}"
BLUEONYX_DOMAIN="${BLUEONYX_DOMAIN:-local}"

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Predefined actions

echo "=========================================="
echo "Installing BlueOnyx ${BLUEONYX_VERSION}"
echo "=========================================="

# Disable SELinux (required by BlueOnyx)
echo "Disabling SELinux..."
if [ -f /etc/selinux/config ]; then
  sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config
  setenforce 0 2>/dev/null || true
fi

# Install BlueOnyx YUM repository
echo "Installing BlueOnyx repository..."
if ! dnf install -y "http://devel.blueonyx.it/pub/${BLUEONYX_VERSION}.rpm"; then
  echo "ERROR: Failed to install BlueOnyx repository" >&2
  exitCode=1
  exit $exitCode
fi

# BlueOnyx ships a patched Postfix build that conflicts with AlmaLinux's
# newer package. Remove the base package so the group can install its build.
echo "Preparing BlueOnyx package replacements..."
if rpm -q postfix >/dev/null 2>&1 && ! dnf remove -y postfix; then
  echo "ERROR: Failed to remove the conflicting AlmaLinux Postfix package" >&2
  exitCode=1
  exit $exitCode
fi

# Install BlueOnyx and all dependencies (~900-1200 RPMs)
echo "Installing BlueOnyx packages (this will take several minutes)..."
if ! dnf groupinstall -y blueonyx; then
  echo "ERROR: Failed to install BlueOnyx packages" >&2
  exitCode=1
  exit $exitCode
fi

echo "BlueOnyx packages installed successfully"

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Configure BlueOnyx for container environment

echo "Configuring BlueOnyx for container environment..."

# Create network configuration script wrapper (non-interactive)
cat > /usr/local/bin/blueonyx-network-setup << 'NETSCRIPT'
#!/usr/bin/env bash
. /usr/local/etc/blueonyx/container-environment.sh
# Non-interactive network setup for BlueOnyx in containers

HOSTNAME="${BLUEONYX_HOSTNAME:-blueonyx}"
DOMAIN="${BLUEONYX_DOMAIN:-local}"
FQDN="${HOSTNAME}.${DOMAIN}"

# Set hostname
hostnamectl set-hostname "$FQDN" 2>/dev/null || echo "$FQDN" > /etc/hostname

# Update /etc/hosts
if ! grep -q "$FQDN" /etc/hosts; then
  echo "127.0.0.1   $FQDN $HOSTNAME localhost" > /etc/hosts
  echo "::1         $FQDN $HOSTNAME localhost" >> /etc/hosts
fi

# Set server name in BlueOnyx config if CCEd is available
if [ -x /usr/sausalito/sbin/cced ]; then
  sleep 2
  /usr/sausalito/bin/cceclient set System.hostname "$HOSTNAME" 2>/dev/null || true
  /usr/sausalito/bin/cceclient set System.domainname "$DOMAIN" 2>/dev/null || true
fi

echo "Network configuration set: $FQDN"
NETSCRIPT

chmod +x /usr/local/bin/blueonyx-network-setup

# Create systemd service for BlueOnyx network setup
cat > /etc/systemd/system/blueonyx-network-setup.service << 'SYSTEMDNET'
[Unit]
Description=BlueOnyx Network Setup for Container
After=network.target cced.init.service
PassEnvironment=BLUEONYX_HOSTNAME BLUEONYX_DOMAIN
Before=httpd.service admserv.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/blueonyx-network-setup
RemainAfterExit=yes
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
SYSTEMDNET

# Initialize BlueOnyx services
echo "Initializing BlueOnyx services..."
if [ -x /usr/sausalito/scripts/initServices.sh ]; then
  /usr/sausalito/scripts/initServices.sh || {
    echo "WARNING: initServices.sh returned non-zero, continuing anyway..." >&2
  }
else
  echo "ERROR: initServices.sh not found" >&2
  exitCode=1
  exit $exitCode
fi

# Ensure Apache loads the module required by BlueOnyx authentication config.
echo "Configuring Apache modules..."
if [ ! -f /usr/lib64/httpd/modules/mod_authnz_external.so ]; then
  echo "ERROR: mod_authnz_external is not installed" >&2
  exit 1
fi
mkdir -p /etc/httpd/conf.modules.d
cat > /etc/httpd/conf.modules.d/10-auth_external.conf << 'MODULEEOF'
LoadModule authnz_external_module modules/mod_authnz_external.so
MODULEEOF

# Use packaged Dovecot DH parameters when available; create per-container
# certificates at runtime so private keys are not embedded in the image.
echo "Configuring Dovecot DH parameters..."
if [ ! -s /etc/dovecot/dh.pem ] && [ -s /usr/share/dovecot/dh.pem ]; then
  cp /usr/share/dovecot/dh.pem /etc/dovecot/dh.pem
  chmod 644 /etc/dovecot/dh.pem
fi

# 07-cleanup.sh restores application and systemd bootstrap unit links after
# the generated Docker cleanup removes all target wants links.
echo "BlueOnyx systemd services will be enabled after generated cleanup"

# Create startup info script
cat > /usr/local/bin/blueonyx-info << 'INFOEOF'
#!/usr/bin/env bash
# Display BlueOnyx access information

HOSTNAME=$(hostname -f 2>/dev/null || hostname)
IP_ADDR=$(hostname -I 2>/dev/null | awk '{print $1}')

cat << INFO

========================================
BlueOnyx Control Panel Ready
========================================

Web Interface (HTTPS):
  https://${IP_ADDR}:81/
  https://${HOSTNAME}:81/

Admin Login:
  Username: admin
  Password: (set on first login)

Root SSH Access:
  Username: root

Services Status:
  CCEd:       $(systemctl is-active cced.init 2>/dev/null || echo "unknown")
  AdmServ:    $(systemctl is-active admserv 2>/dev/null || echo "unknown")
  Apache:     $(systemctl is-active httpd 2>/dev/null || echo "unknown")
  MySQL:      $(systemctl is-active mariadb 2>/dev/null || echo "unknown")

========================================

For more info: https://www.blueonyx.it/

INFO
INFOEOF

chmod +x /usr/local/bin/blueonyx-info

# Create container startup wrapper
cat > /usr/local/bin/blueonyx-startup << 'STARTEOF'
#!/usr/bin/env bash
set -euo pipefail
. /usr/local/etc/blueonyx/container-environment.sh
# BlueOnyx container startup tasks

echo "Waiting for CCEd to finish initial construction..."
cced_timeout=900
cced_count=0
while [ "$cced_count" -lt "$cced_timeout" ]; do
  cced_state="$(systemctl show --property=ActiveState --value cced.construct.service 2>/dev/null || true)"
  case "$cced_state" in
    active|failed) break ;;
    inactive)
      if ! systemctl is-enabled --quiet cced.construct.service; then
        break
      fi
      ;;
  esac
  sleep 1
  cced_count=$((cced_count + 1))
done
if [ "$cced_count" -ge "$cced_timeout" ]; then
  echo "WARNING: CCEd construction did not finish before the timeout" >&2
fi

# Start core services after first-boot constructors have finished changing them.
if ! systemctl start httpd.service mariadb.service admserv-php-fpm.service admserv.service postfix.service; then
  echo "ERROR: A required BlueOnyx service failed to start" >&2
  exit 1
fi

/usr/local/bin/blueonyx-network-setup
/usr/local/bin/blueonyx-env-config

# Start optional services only when environment configuration left them enabled.
for unit in named-chroot valkey dovecot proftpd; do
  if systemctl is-enabled --quiet "$unit.service"; then
    if ! systemctl start "$unit.service"; then
      echo "ERROR: Enabled service failed to start: $unit.service" >&2
      exit 1
    fi
  fi
done

/usr/local/bin/blueonyx-info
STARTEOF

chmod +x /usr/local/bin/blueonyx-startup

# Create systemd service to run startup tasks
cat > /etc/systemd/system/blueonyx-startup.service << 'SYSTEMDSTART'
[Unit]
Description=BlueOnyx Container Startup Tasks
After=network.target blueonyx-storage-setup.service cced.init.service admserv-php-fpm.service admserv.service mariadb.service postfix.service named-chroot.service dovecot.service proftpd.service valkey.service
Wants=blueonyx-storage-setup.service cced.init.service admserv-php-fpm.service admserv.service mariadb.service postfix.service named-chroot.service dovecot.service proftpd.service valkey.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/blueonyx-startup
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=1200

[Install]
WantedBy=multi-user.target
SYSTEMDSTART


# Store application data on the persistent /data volume before service startup.
cat > /usr/local/bin/blueonyx-storage-setup << 'STORAGEEOF'
#!/usr/bin/env bash
set -euo pipefail

mkdir -p /data
chmod 0755 /data

link_persistent_dir() {
  local source_path="$1"
  local data_path="$2"

  mkdir -p "$(dirname "$data_path")" "$data_path"
  if [ -L "$source_path" ]; then
    [ "$(readlink -f "$source_path")" = "$(readlink -f "$data_path")" ] || {
      echo "ERROR: $source_path points to an unexpected target" >&2
      return 1
    }
    return 0
  fi

  mkdir -p "$source_path"
  if [ -z "$(find "$data_path" -mindepth 1 -print -quit)" ]; then
    cp -a "$source_path/." "$data_path/"
    chown --reference="$source_path" "$data_path"
  fi
  rm -rf -- "$source_path"
  ln -s "$data_path" "$source_path"
}

link_persistent_dir /var/lib/mysql /data/db/mariadb
link_persistent_dir /var/lib/valkey /data/db/valkey
link_persistent_dir /home /data/home
link_persistent_dir /var/www /data/www
link_persistent_dir /var/named /data/dns
if [ -f /var/named/chroot/etc/named.conf.include ]; then
  ln -sfn /var/named/chroot/etc/named.conf.include /etc/named.conf.include
fi
STORAGEEOF
chmod 0755 /usr/local/bin/blueonyx-storage-setup

cat > /etc/systemd/system/blueonyx-storage-setup.service << 'STORAGESERVICE'
[Unit]
Description=Prepare BlueOnyx persistent application storage
Before=cced.init.service cced.construct.service mariadb.service valkey.service named-chroot-setup.service named-chroot.service httpd.service admserv.service admserv-php-fpm.service dovecot.service postfix.service proftpd.service blueonyx-network-setup.service blueonyx-startup.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/blueonyx-storage-setup
RemainAfterExit=yes
STORAGESERVICE


# Create persistent data directories
mkdir -p /data/db/mariadb
mkdir -p /data/db/valkey
mkdir -p /data/home
mkdir -p /data/www
mkdir -p /data/dns
mkdir -p /config/ssl/certs
mkdir -p /config/ssl/private
mkdir -p /logs

# Create volume mount info
mkdir -p /usr/local/share/template-files/config
cat > /usr/local/share/template-files/config/README-volumes.txt << 'VOLEOF'
BlueOnyx Container Volumes
==========================

Required volumes for persistent data:

/data/db/mariadb  - MariaDB databases
/data/db/valkey   - Valkey data
/data/home        - User home directories and Dovecot mail
/data/www         - Web hosting files
/data/dns         - BIND DNS zones
/config/ssl       - SSL/TLS certificates (self-signed and Let's Encrypt)
  ├── certs/      - Certificate files
  ├── private/    - Private keys
  └── letsencrypt/ - Let's Encrypt certificates
/logs/letsencrypt - Certbot logs

Example docker run:
  -v blueonyx-data:/data
  -v blueonyx-config:/config
  -v blueonyx-logs:/logs

VOLEOF

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Main script

echo ""
echo "=========================================="
echo "BlueOnyx ${BLUEONYX_VERSION} installation complete!"
echo "=========================================="
echo ""
echo "IMPORTANT: This container requires:"
echo "  - Privileged mode: --privileged"
echo "  - Cgroup access: -v /sys/fs/cgroup:/sys/fs/cgroup:rw"
echo "  - Port mapping: -p 81:81"
echo ""
echo "On first start, admin user will be created."
echo "Access the web interface at https://IP:81/"
echo ""

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# Set the exit code
# exitCode is already set above on errors
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
exit $exitCode
