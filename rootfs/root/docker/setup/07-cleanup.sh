#!/usr/bin/env bash
# shellcheck shell=bash
# - - - - - - - - - - - - - - - - - - - - - - - - -
##@Version           :  202612301446-git
# @@Author           :  CasjaysDev
# @@Contact          :  CasjaysDev <docker-admin@casjaysdev.pro>
# @@License          :  WTFPL
# @@Copyright        :  Copyright 2026 CasjaysDev
# @@Created          :  Wed Dec 30 02:46:07 PM EST 2026
# @@File             :  07-cleanup.sh
# @@Description      :  script to run cleanup
# @@Changelog        :  newScript
# @@Other            :  N/A
# @@Resource         :  N/A
# @@Terminal App     :  yes
# @@sudo/root        :  yes
# @@Template         :  templates/dockerfiles/init_scripts/07-cleanup.sh
# - - - - - - - - - - - - - - - - - - - - - - - - -
# shellcheck disable=SC1001,SC1003,SC2001,SC2003,SC2016,SC2031,SC2090,SC2115,SC2120,SC2155,SC2199,SC2229,SC2317,SC2329
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set bash options
set -eo pipefail
__is_true() {
  local value="${1:-}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  case "${value,,}" in
  1|y|t|yes|true|on|ok|okay|enable|enabled) return 0 ;;
  yep|yup|yeah|ja|aye|si|oui|da|hai|affirmative|accept) return 0 ;;
  allow|grant|agree|approve|confirm|permit|include|active|sure|totally|always) return 0 ;;
  *) return 1 ;;
  esac
}
__is_false() {
  local value="${1:-}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  case "${value,,}" in
  0|n|f|no|false|off|disable|disabled) return 0 ;;
  nope|nah|nay|nee|nix|nein|non|niet|iie|lie|negative|reject) return 0 ;;
  block|revoke|deny|disagree|decline|cancel|forbid|exclude|inactive|noway|never|none) return 0 ;;
  *) return 1 ;;
  esac
}
if __is_true "$DEBUGGER"; then
  echo "Enabling debugging"
  set -x"$DEBUGGER_OPTIONS"
fi
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Load functions
__find_and_remove() { [ -z "$1" ] || find "${2:-/etc}" -iname "$1" -exec rm -Rf {} + 2>/dev/null; }
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set env variables
exitCode=0

# - - - - - - - - - - - - - - - - - - - - - - - - -
# Predefined actions
if [ -d "/tmp" ]; then rm -Rf "/tmp"/*; fi
if [ -d "$HOME/.cache" ]; then rm -Rf "$HOME/.cache"; fi

# Restore required systemd bootstrap units removed by the generated cleanup.
sysinit_wants="/etc/systemd/system/sysinit.target.wants"
mkdir -p "$sysinit_wants"
for unit in \
  systemd-sysusers.service \
  systemd-tmpfiles-setup-dev-early.service \
  systemd-tmpfiles-setup-dev.service \
  systemd-tmpfiles-setup.service; do
  unit_file="/usr/lib/systemd/system/$unit"
  if [ -f "$unit_file" ]; then
    ln -sfn "$unit_file" "$sysinit_wants/$unit"
  else
    echo "ERROR: Required systemd bootstrap unit is missing: $unit" >&2
    exit 1
  fi
done

# Enable BlueOnyx services after generated cleanup removed their boot links.
service_wants="/etc/systemd/system/multi-user.target.wants"
mkdir -p "$service_wants"
for unit in \
  cced.init.service \
  cced.construct.service \
  admserv-php-fpm.service \
  admserv.service \
  httpd.service \
  mariadb.service \
  named-chroot.service \
  dovecot.service \
  postfix.service \
  proftpd.service \
  valkey.service \
  blueonyx-storage-setup.service \
  blueonyx-network-setup.service \
  blueonyx-startup.service; do
  unit_file="/usr/lib/systemd/system/$unit"
  if [ ! -f "$unit_file" ]; then
    unit_file="/etc/systemd/system/$unit"
  fi
  if [ -f "$unit_file" ]; then
    ln -sfn "$unit_file" "$service_wants/$unit"
  else
    echo "ERROR: Required BlueOnyx service unit is missing: $unit" >&2
    exit 1
  fi
done
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Main script

# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set the exit code
exitCode=$?
# - - - - - - - - - - - - - - - - - - - - - - - - -
exit $exitCode
# - - - - - - - - - - - - - - - - - - - - - - - - -
# ex: ts=2 sw=2 et filetype=sh
# - - - - - - - - - - - - - - - - - - - - - - - - -
