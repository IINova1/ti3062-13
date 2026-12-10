#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get -y -o Acquire::Retries=5 install postgresql postgresql-client
ver=$(pg_lsclusters --no-header | awk 'NR==1 {print $1}')
conf="/etc/postgresql/$ver/main"
systemctl stop postgresql
install -d -o postgres -g postgres -m 0700 /etc/postgresql/ti3062
pki=/etc/postgresql/ti3062
curl -fsS --retry 5 http://10.13.1.10/instalacion/cliente.crt -o "$pki/cliente.crt"
openssl x509 -in "$pki/cliente.crt" -noout -subject | grep -q recepcion13
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -subj '/CN=bd-13' -addext 'subjectAltName=IP:10.13.2.10,DNS:bd-13' -keyout "$pki/servidor.key" -out "$pki/servidor.crt" 2>/dev/null
chown -R postgres:postgres "$pki"
chmod 0600 "$pki/servidor.key"
cat >>"$conf/postgresql.conf" <<EOF
listen_addresses = 'localhost,10.13.2.10'
ssl = on
ssl_ca_file = '$pki/cliente.crt'
ssl_cert_file = '$pki/servidor.crt'
ssl_key_file = '$pki/servidor.key'
EOF
cat >"$conf/pg_hba.conf" <<'EOF'
local   all        postgres                        peer
hostssl ti3062_13  recepcion13  10.13.1.10/32       cert
EOF
# El nuevo esquema se carga por socket local, como administrador de la BD.
systemctl start postgresql
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 < /opt/ti3062/esquema.sql
install -m 0750 /opt/ti3062/respaldo.sh /usr/local/sbin/ti3062-respaldo
printf '17 3 * * * root /usr/local/sbin/ti3062-respaldo\n' >/etc/cron.d/ti3062-respaldo
chmod 0644 /etc/cron.d/ti3062-respaldo
/usr/local/sbin/ti3062-respaldo
testdb=validacion_restauracion13
runuser -u postgres -- createdb "$testdb"
runuser -u postgres -- pg_restore --exit-on-error -d "$testdb" < "$(ls -t /respaldos/*.dump | head -1)"
for base in ti3062_13 "$testdb"; do
  runuser -u postgres -- psql -XAt -d "$base" -c 'SELECT md5(string_agg(id::text || nombre, chr(10) ORDER BY id)) FROM productos;'
done | tee /var/log/ti3062-restauracion.log
[[ $(sort -u /var/log/ti3062-restauracion.log | wc -l) == 1 ]]
runuser -u postgres -- dropdb "$testdb"
echo "bd-13 RESTAURACION_VERIFICADA $(head -1 /var/log/ti3062-restauracion.log)" >/dev/console
cp /opt/ti3062/ubuntu.sources.original /etc/apt/sources.list.d/ubuntu.sources
echo 'bd-13 POSTGRES_LISTO' >/dev/console
