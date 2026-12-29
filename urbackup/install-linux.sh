#!/usr/bin/env bash
# Installs the UrBackup client on a Linux server and connects it to the backup server.
#
#   sudo ./install-linux.sh check                   checks only, changes nothing
#   sudo ./install-linux.sh install [options]       install or repair, then connect
#
# Options (asked for if missing):
#   --server <url>      e.g. urbackup://backup.example.com (port 55415 is the default)
#   --name <name>       name of the client, exactly as created on the backup server
#   --key <key>         authentication key of the client (or variable URBACKUP_KEY)
#   --lan               server in the network of the backup server: open the local backup ports
#   --internet-only     server anywhere else: never open them
#                       (without either: closed if the IP looks public, which can be wrong,
#                       because some home networks use public address ranges)
#
# new-client.ps1 creates the client on the backup server and prints the finished command.
# Which folders are backed up, and when, comes from the group on the backup server.
# Updates arrive through the backup server as well, so this runs only once per server.
set -euo pipefail

UPDATE_URL=https://update.urbackup.org/2.5.x
CTL=/usr/local/bin/urbackupclientctl
# Folders of the group "Linux Server" (README.md), used to warn about data outside of them
COVERED=(/etc /home /root /opt /var /srv /usr/local)

MODE=install
SERVER=""
NAME=""
KEY=${URBACKUP_KEY:-}
NETWORK=auto
TMP=""

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m ok\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mERR\033[0m %s\n' "$*" >&2; exit 1; }

cleanup() { [ -z "$TMP" ] || rm -rf "$TMP"; }
trap cleanup EXIT

# ---------------------------------------------------------------- helpers

# ask <variable> <question> [silent] – reads from the terminal, so "curl … | sudo bash" works
ask() {
  local answer=""
  [ -z "${!1}" ] || return 0
  { : < /dev/tty; } 2>/dev/null || die "$2 is missing (see the options in the header)"
  if [ "${3:-}" = silent ]; then
    read -rsp "$2: " answer < /dev/tty; echo
  else
    read -rp "$2: " answer < /dev/tty
  fi
  [ -n "$answer" ] || die "$2 is missing"
  printf -v "$1" '%s' "$answer"
}

fetch() { # fetch <url> <file>
  if command -v curl > /dev/null; then
    curl -fsSL --proto '=https' --retry 3 -o "$2" "$1"
  elif command -v wget > /dev/null; then
    wget -q --https-only -O "$2" "$1"
  else
    die "curl or wget is needed"
  fi
}

# Value of a field from "urbackupclientctl status" (JSON)
status() {
  { "$CTL" status 2>/dev/null || true; } | tr -d '\n' \
    | sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"?([^\",}]*).*/\1/p"
}

# Over the Internet, or directly in the network of the backup server
connected() {
  [ "$(status internet_connected)" = true ] || [ "$(status internet_status)" = connected_local ]
}

config_file() {
  if [ ! -e /etc/debian_version ] && [ -e /etc/sysconfig ]; then
    echo /etc/sysconfig/urbackupclient
  else
    echo /etc/default/urbackupclient
  fi
}

has_public_ip() {
  local src
  src=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -nE 's/.* src ([0-9.]+).*/\1/p' | head -n 1)
  case "$src" in
    ""|10.*|127.*|169.254.*|192.168.*) return 1 ;;
    172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 1 ;;
    100.6[4-9].*|100.[7-9][0-9].*|100.1[01][0-9].*|100.12[0-7].*) return 1 ;;
  esac
}

is_covered() {
  local dir
  for dir in "${COVERED[@]}"; do
    case "$1/" in "$dir"/*) return 0 ;; esac
  done
  return 1
}

# Data that the backup would miss: other disks and links out of the backed-up folders
check_coverage() {
  local target link found=0
  while read -r target; do
    case "$target" in
      /|/boot*|/usr|/tmp|/dev*|/proc*|/sys*|/run*|/snap*|/var/lib/docker/*|/var/lib/containerd/*) continue ;;
    esac
    is_covered "$target" && continue
    warn "not in the backup: $target (own disk or share)"
    found=1
  done < <(findmnt -rno TARGET -t ext2,ext3,ext4,xfs,btrfs,zfs,f2fs,ntfs,ntfs3,fuseblk,exfat,nfs,nfs4,cifs 2>/dev/null)

  while read -r link; do
    target=$(readlink -f "$link" 2>/dev/null) || continue
    case "$target" in /usr/*|/lib*|/bin*|/sbin*|/run*|/proc*|/sys*|/dev*|/tmp*) continue ;; esac
    is_covered "$target" && continue
    warn "not in the backup: $link points to $target"
    found=1
  done < <(find /home /root /opt /srv /var /usr/local -xdev -maxdepth 4 \
             -path /var/lib/docker/overlay2 -prune -o -type l -print 2>/dev/null)

  if [ "$found" -eq 1 ]; then
    warn "add these folders to the client on the backup server (Settings → Clients → File backups)"
  else
    ok "no data found outside of the backed-up folders"
  fi
}

show_status() {
  if [ ! -x "$CTL" ]; then
    info "UrBackup client: not installed"
    return
  fi
  info "UrBackup client: $("$CTL" --version 2>&1 | tail -n 1)"
  if connected; then
    ok "connected to the backup server ($(status internet_status))"
  elif "$CTL" status > /dev/null 2>&1; then
    warn "not connected to the backup server: $(status internet_status)"
  else
    warn "the service doesn't answer: systemctl status urbackupclientbackend"
  fi
}

# ---------------------------------------------------------------- install

install_client() {
  local url
  TMP=$(mktemp -d)
  info "looking for the current version"
  fetch "$UPDATE_URL/UrBackupUpdateLinux.url" "$TMP/url"
  url=$(tr -d '[:space:]' < "$TMP/url")
  case "$url" in
    https://github.com/uroni/urbackup_backend/*|https://hndl.urbackup.org/*) ;;
    *) die "unexpected download address: $url" ;;
  esac
  info "downloading ${url##*/download/}"
  fetch "$url" "$TMP/install.sh"
  head -n 1 "$TMP/install.sh" | grep -q '^#!/bin/sh' || die "the download is not an installer"
  info "installing"
  sh "$TMP/install.sh" -- silent > "$TMP/install.log" 2>&1 < /dev/null \
    || { tail -n 20 "$TMP/install.log" >&2; die "the installer failed"; }
  [ -x "$CTL" ] || die "the installer finished, but $CTL is missing"
  ok "client installed"
}

# INTERNET_ONLY=true: the client connects out and opens no ports of its own
set_network() {
  local file value=false
  file=$(config_file)
  if [ "$NETWORK" = internet ] || { [ "$NETWORK" = auto ] && has_public_ip; }; then
    value=true
  fi
  [ -e "$file" ] || { warn "$file is missing, local ports stay at their default"; return; }
  if grep -q '^INTERNET_ONLY=' "$file"; then
    sed -i "s/^INTERNET_ONLY=.*/INTERNET_ONLY=$value/" "$file"
  else
    echo "INTERNET_ONLY=$value" >> "$file"
  fi
  if command -v systemctl > /dev/null; then
    systemctl restart urbackupclientbackend
  else
    /etc/init.d/urbackupclientbackend restart > /dev/null
  fi
  if [ "$value" = true ]; then
    ok "local backup ports closed (the client only connects out)"
    [ "$NETWORK" = internet ] \
      || warn "the IP looks public. Is this server in the network of the backup server? Then run it again with --lan"
  else
    ok "local backup ports open, for fast backups in the network of the backup server"
  fi
}

connect() {
  local i
  for i in $(seq 1 30); do
    "$CTL" status > /dev/null 2>&1 && break
    [ "$i" -lt 30 ] || die "the service doesn't start: systemctl status urbackupclientbackend"
    sleep 1
  done
  "$CTL" set-settings --server-url "$SERVER" --name "$NAME" --authkey "$KEY" \
    || die "the client refused the settings"
  # A client that was connected before looks for a local server first, for 3 minutes
  info "waiting for the backup server (up to 4 minutes)"
  for i in $(seq 1 120); do
    if connected; then
      ok "connected as \"$NAME\", the first backup starts on its own in the time window of the group"
      return
    fi
    sleep 2
  done
  warn "no connection yet: $(status internet_status)"
  warn "check name, key and port 55415, then run: install-linux.sh check"
}

# ---------------------------------------------------------------- main

if [ $# -gt 0 ]; then
  case "$1" in
    check|install) MODE=$1; shift ;;
    -h|--help) MODE=help ;;
  esac
fi
while [ $# -gt 0 ] && [ "$MODE" != help ]; do
  case "$1" in
    --server|--name|--key)
      [ $# -ge 2 ] || die "$1 needs a value"
      case "$1" in --server) SERVER=$2 ;; --name) NAME=$2 ;; --key) KEY=$2 ;; esac
      shift 2 ;;
    --internet-only) NETWORK=internet; shift ;;
    --lan) NETWORK=lan; shift ;;
    *) die "unknown option: $1" ;;
  esac
done

case "$MODE" in
  help)
    echo "usage: install-linux.sh check | install --server <url> --name <name> --key <key> [--internet-only|--lan]"
    ;;
  check)
    show_status
    check_coverage
    ;;
  install)
    [ "$(id -u)" -eq 0 ] || die "please run as root (sudo)"
    ask SERVER "Server address (urbackup://…)"
    ask NAME "Client name"
    ask KEY "Authentication key" silent
    case "$SERVER" in
      urbackup://*|ws://*|wss://*) ;;
      *://*) die "the server address must start with urbackup://, ws:// or wss://" ;;
      *) SERVER="urbackup://$SERVER" ;;
    esac
    install_client
    set_network
    connect
    check_coverage
    ;;
esac
