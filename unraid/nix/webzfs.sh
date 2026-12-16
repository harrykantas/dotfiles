#!/bin/bash
# WebZFS on Unraid (no systemd): start | stop | restart | status.
# Installed to /nix/unraid/webzfs.sh. Started by activate.sh at array start,
# stopped by the "stopping" event hook (boot/nix-unraid.sh) so it doesn't keep
# /nix busy and hang the array stop.
#
# http://<server>:26619, log in with root's password (PAM). Runs as root, so it
# calls zfs/zpool directly (Unraid's own binaries, see flake.nix), no sudo.
# State + secret key: /nix/unraid/webzfs/. Log: /var/log/webzfs.log.
# Without systemd, WebZFS's scheduled tasks, System Services page and ZED
# start/stop don't work; snapshots/replication stay with BuddyBackup.
set -u
STATE=/nix/unraid/webzfs
PIDFILE=/run/webzfs.pid
LOG=/var/log/webzfs.log
PORT=26619
BIN=/root/.nix-profile/bin/webzfs
# Reverse proxies whose X-Forwarded-Proto/-For WebZFS trusts. The router (10.0.0.1)
# serves https://zfs.kant.as; without this, WebZFS builds http:// redirects
# (e.g. /utils/settings -> /utils/settings/) and pages behind the proxy break.
PROXY_IPS=10.0.0.1

running() { [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }

start() {
  running && { echo "webzfs already running (pid $(cat "$PIDFILE"))"; return 0; }
  [ -x "$BIN" ] || { echo "webzfs: $BIN missing (make home)"; return 1; }
  # Nix's pam_unix always verifies passwords via the NixOS helper path
  # /run/wrappers/bin/unix_chkpwd; without it every login fails with
  # "cannot retrieve authentication info". /run is RAM, so recreate it each start.
  mkdir -p /run/wrappers/bin
  ln -sfn /root/.local/share/webzfs/unix_chkpwd /run/wrappers/bin/unix_chkpwd
  mkdir -p "$STATE"; chmod 700 "$STATE"
  if [ ! -s "$STATE/env" ]; then
    (umask 077; echo "SECRET_KEY=$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')" > "$STATE/env")
  fi
  set -a; . "$STATE/env"; set +a
  # python-jose's bypass needs an empty key (see flake.nix); never start with a weak one.
  [ "${#SECRET_KEY}" -ge 32 ] || { echo "webzfs: bad SECRET_KEY in $STATE/env"; return 1; }

  local pkg; pkg=$(dirname "$(dirname "$(readlink -f "$BIN")")")
  cd "$pkg/opt/webzfs" || return 1
  HOME=$STATE WEBZFS_STATE_DIR=$STATE \
  HOST=0.0.0.0 BIND_IP=0.0.0.0 PORT=$PORT \
  FORWARDED_ALLOW_IPS="127.0.0.1,::1,$PROXY_IPS" \
  SETTINGS_MODULE=config.settings.base CAPTION="webzfs (unraid)" \
    setsid "$BIN" >>"$LOG" 2>&1 < /dev/null &
  echo $! > "$PIDFILE"
  sleep 2
  if running; then
    logger -t nix-unraid "webzfs started on :$PORT (pid $(cat "$PIDFILE"))"
  else
    echo "webzfs failed to start, see $LOG"; logger -t nix-unraid "webzfs failed to start, see $LOG"; return 1
  fi
}

stop() {
  running || { rm -f "$PIDFILE"; return 0; }
  local pid; pid=$(cat "$PIDFILE")
  kill -TERM "$pid"
  for _ in $(seq 15); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  kill -0 "$pid" 2>/dev/null && kill -KILL "$pid"
  rm -f "$PIDFILE"
  logger -t nix-unraid "webzfs stopped"
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop; start ;;
  status) if running; then echo "running (pid $(cat "$PIDFILE")) on :$PORT"; else echo "stopped"; exit 3; fi ;;
  *) echo "usage: $0 start|stop|restart|status"; exit 2 ;;
esac
