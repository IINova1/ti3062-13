#!/bin/bash
set -euo pipefail
source /opt/ti3062/config
export DEBIAN_FRONTEND=noninteractive
apt-get -y -o Acquire::Retries=5 install apache2 libapache2-mod-php php-pgsql postgresql-client
install -d -m 0755 /var/www/ti3062 /var/www/ti3062/instalacion
install -d -o root -g www-data -m 0750 /etc/recepcion13
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -subj '/CN=recepcion13' -addext 'basicConstraints=critical,CA:TRUE' -keyout /etc/recepcion13/cliente.key -out /etc/recepcion13/cliente.crt 2>/dev/null
chown www-data:www-data /etc/recepcion13/cliente.key
chmod 0600 /etc/recepcion13/cliente.key
chmod 0644 /etc/recepcion13/cliente.crt
install -m 0644 /etc/recepcion13/cliente.crt /var/www/ti3062/instalacion/cliente.crt
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -subj '/CN=web-13' -addext "subjectAltName=DNS:web-13,IP:10.13.1.10,IP:127.0.0.1" -keyout /etc/ti3062/web.key -out /etc/ti3062/web.crt 2>/dev/null
chmod 0600 /etc/ti3062/web.key
install -m 0644 /opt/ti3062/index.php /var/www/ti3062/index.php
a2enmod proxy proxy_http ssl headers >/dev/null
cat >/etc/apache2/conf-available/ti3062-instalacion.conf <<'EOF'
ProxyRequests Off
ProxyPass "/paquetes/" "http://archive.ubuntu.com/ubuntu/" connectiontimeout=8 timeout=90
<Location "/paquetes/">
    Require ip 10.13.2.10
</Location>
<Directory "/var/www/ti3062/instalacion">
    Require ip 10.13.2.10
</Directory>
EOF
cat >/etc/apache2/sites-available/ti3062.conf <<EOF
ServerName web-13
<Directory "/var/www/ti3062">
    Options -Indexes
    DirectoryIndex index.php
    <Limit GET HEAD>
        Require all granted
    </Limit>
    <LimitExcept GET HEAD>
        Require ip $ADMIN_IP 127.0.0.1
    </LimitExcept>
</Directory>
<VirtualHost *:80>
    DocumentRoot /var/www/ti3062
</VirtualHost>
<VirtualHost *:443>
    SSLEngine on
    SSLCertificateFile /etc/ti3062/web.crt
    SSLCertificateKeyFile /etc/ti3062/web.key
    DocumentRoot /var/www/ti3062
</VirtualHost>
EOF
# La inscripción y el espejo de paquetes se retiran cuando la base ya acepta TLS.
a2enconf ti3062-instalacion >/dev/null
a2dissite 000-default >/dev/null
a2ensite ti3062 >/dev/null
apache2ctl configtest
systemctl restart apache2
echo 'web-13 APACHE_LISTO' >/dev/console
for i in $(seq 1 160); do
    ( timeout 4 openssl s_client -starttls postgres -connect 10.13.2.10:5432 -showcerts </dev/null 2>/dev/null || true ) | sed -n '/BEGIN CERTIFICATE/,/END CERTIFICATE/p' > /etc/recepcion13/server.tmp
    if openssl x509 -in /etc/recepcion13/server.tmp -noout -checkip 10.13.2.10 2>/dev/null | grep -q 'does match'; then break; fi
    sleep 8
done
openssl x509 -in /etc/recepcion13/server.tmp -out /etc/recepcion13/server.crt
chmod 0644 /etc/recepcion13/server.crt
install -d -m 0755 /etc/postgresql-common
libdir=$(pg_config --sysconfdir 2>/dev/null || echo /etc/postgresql-common)
cat >"$libdir/pg_service.conf" <<'EOF'
[recepcion13]
host=10.13.2.10
port=5432
dbname=ti3062_13
user=recepcion13
connect_timeout=5
sslmode=verify-full
sslrootcert=/etc/recepcion13/server.crt
sslcert=/etc/recepcion13/cliente.crt
sslkey=/etc/recepcion13/cliente.key
EOF
chmod 0644 "$libdir/pg_service.conf"
for i in $(seq 1 30); do
    if runuser -u www-data -- psql 'service=recepcion13' -Atc 'select count(*) from productos' >/dev/null 2>&1; then break; fi
    sleep 3
done
runuser -u www-data -- psql 'service=recepcion13' -Atc 'select current_user,current_database()' | tee /dev/console
a2disconf ti3062-instalacion >/dev/null
rm -f /var/www/ti3062/instalacion/cliente.crt
systemctl reload apache2
tar -czf /respaldos/web-configuracion.tgz /etc/apache2/sites-available/ti3062.conf /var/www/ti3062/index.php
echo 'web-13 APLICACION_LISTA' >/dev/console
