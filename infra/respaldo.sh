#!/bin/bash
set -euo pipefail
umask 077
mountpoint -q /respaldos
[[ "$(findmnt -n -o SOURCE --target /respaldos)" == /dev/mapper/respaldos13 ]]
exec 9>/run/lock/ti3062-respaldo.lock
flock -n 9 || exit 0
temporal=$(mktemp /respaldos/.respaldo.XXXXXX)
trap 'rm -f -- "$temporal"' EXIT
runuser -u postgres -- pg_dump -Fc ti3062_13 >"$temporal"
runuser -u postgres -- pg_restore --list <"$temporal" >/dev/null
mv -- "$temporal" "/respaldos/ti3062_13-$(date -u +%Y%m%dT%H%M%SZ).dump"
find /respaldos -maxdepth 1 -name 'ti3062_13-*.dump' -type f -mtime +7 -delete

