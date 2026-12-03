#!/bin/sh
# Rotate this host's keys and certificates in one go, for when an algorithm or a key is in doubt.
#
#   sudo sh deploy/rotate-keys.sh [ssh] [certs]      (no argument: both)
#
# ssh    New RSA 4096 SSH host key. Clients must replace the server's line in known_hosts:
#        the new fingerprint is printed at the end.
# certs  Moves Traefik's acme.json aside, so Let's Encrypt issues new certificates (with
#        ACME_KEY_TYPE, RSA4096 by default) on the next request to each app. Mind the limit of
#        50 new certificates per domain per week.
#
# Run it from the folder that holds compose.yaml's parent, as root, on the Apperator host.
set -eu
what="${*:-ssh certs}"
stamp=$(date +%Y%m%d-%H%M%S)
cd "$(dirname "$0")"

case " $what " in *" ssh "*)
  echo "SSH: new RSA 4096 host key"
  for f in /etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_rsa_key.pub; do [ -f "$f" ] && mv "$f" "$f.$stamp"; done
  ssh-keygen -q -t rsa -b 4096 -N "" -f /etc/ssh/ssh_host_rsa_key
  sshd -t
  systemctl reload ssh 2>/dev/null || systemctl reload sshd
  echo "SSH: new host key $(ssh-keygen -lf /etc/ssh/ssh_host_rsa_key.pub | cut -d' ' -f2). Update known_hosts on every client."
;; esac

case " $what " in *" certs "*)
  vol=$(docker volume ls -q | grep -E '(^|_)letsencrypt$' | head -1)
  [ -n "$vol" ] || { echo "certs: no letsencrypt volume found"; exit 1; }
  dir=$(docker volume inspect -f '{{.Mountpoint}}' "$vol")
  echo "certs: moving $dir/acme.json aside and restarting Traefik"
  [ -f "$dir/acme.json" ] && mv "$dir/acme.json" "$dir/acme.json.$stamp"
  docker compose -f compose.yaml restart traefik
  echo "certs: Traefik asks for new certificates as each app is next opened."
;; esac
