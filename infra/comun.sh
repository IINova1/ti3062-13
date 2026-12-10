#!/bin/bash
set -euo pipefail
umask 077
source /opt/ti3062/config
export DEBIAN_FRONTEND=noninteractive
hostnamectl set-hostname "$HOST"
sed -i '/^127\.0\.1\.1[[:space:]]/d' /etc/hosts
echo "127.0.1.1 $HOST" >> /etc/hosts
apt-get -o Acquire::Retries=5 update
apt-get -y -o Acquire::Retries=5 install auditd ufw cryptsetup libpam-google-authenticator openssl curl cron
for par in administracion:admin desarrollo:dev auditoria:audit; do
    grupo="${par%:*}13"; usuario="${par#*:}13"
    install -d -o "$usuario" -g "$grupo" -m 2770 "/srv/$grupo"
done
printf 'admin13 ALL=(ALL:ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/90-ti3062-admin
servicio=apache2
[[ "$HOST" == bd-13 ]] && servicio=postgresql
printf 'dev13 ALL=(root) NOPASSWD: /usr/bin/systemctl is-active %s\naudit13 ALL=(root) NOPASSWD: /usr/sbin/auditctl -l\n' "$servicio" >/etc/sudoers.d/91-ti3062-roles
chmod 0440 /etc/sudoers.d/{90-ti3062-admin,91-ti3062-roles}
visudo -c >/dev/null
install -d -m 0700 /etc/ti3062
if [[ ! -s /home/admin13/.google_authenticator ]]; then
    runuser -u admin13 -- google-authenticator -t -d -f -r 3 -R 30 -w 3 -Q NONE -s /home/admin13/.google_authenticator >/dev/null
fi
# El secreto solo sale del equipo cifrado para el propietario de la llave de inscripción.
head -n 1 /home/admin13/.google_authenticator | openssl pkeyutl -encrypt -pubin -inkey /opt/ti3062/inscripcion.pub -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 | base64 -w0 >/etc/ti3062/inscripcion.enc
printf 'INSCRIPCION_%s=%s\n' "$HOST" "$(cat /etc/ti3062/inscripcion.enc)" >/dev/console
cat >/etc/ssh/sshd_config.d/00-ti3062.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication yes
PubkeyAuthentication yes
AuthenticationMethods publickey
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
MaxSessions 3
AllowGroups administracion13 desarrollo13 auditoria13
EOF
cat >>/etc/ssh/sshd_config <<'EOF'
Match Group administracion13
    AuthenticationMethods publickey,keyboard-interactive:pam
EOF
sed -i -E 's/^@include common-auth$/auth required pam_google_authenticator.so/' /etc/pam.d/sshd
grep -q '^auth required pam_google_authenticator.so' /etc/pam.d/sshd
sshd -t
systemctl reload ssh
cat >/etc/audit/rules.d/55-ti3062.rules <<'EOF'
-w /usr/bin/sudo -p x -k uso_sudo
-w /etc/passwd -p wa -k identidades
-w /etc/sudoers -p wa -k privilegios
-w /etc/sudoers.d/ -p wa -k privilegios
-w /etc/ssh/sshd_config -p wa -k ssh_config
-w /etc/ssh/sshd_config.d/ -p wa -k ssh_config
EOF
systemctl enable --now auditd cron
augenrules --load
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
if [[ "$HOST" == web-13 ]]; then
    ufw allow from "$ADMIN_IP" to any port 22 proto tcp
    ufw allow 80/tcp; ufw allow 443/tcp
else
    ufw allow from 10.13.1.10 to any port 22 proto tcp
    ufw allow from 10.13.1.10 to any port 5432 proto tcp
fi
ufw --force enable
# El instalador solo formatea un disco nuevo de 1 GiB, vacío y sin particiones.
mapfile -t candidatos < <(lsblk -dbn -o PATH,SIZE,TYPE | awk '$2 == 1073741824 && $3 == "disk" {print $1}')
[[ ${#candidatos[@]} == 1 ]]
disco="${candidatos[0]}"
[[ $(lsblk -n -o NAME "$disco" | wc -l) == 1 ]]
[[ -z $(wipefs -n --noheadings -o TYPE "$disco") ]]
head -c 64 /dev/urandom >/etc/ti3062/volumen.key
cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 --batch-mode --key-file /etc/ti3062/volumen.key "$disco"
cryptsetup open --key-file /etc/ti3062/volumen.key "$disco" respaldos13
mkfs.ext4 -q -L respaldos13 /dev/mapper/respaldos13
mkdir -p /respaldos
mount /dev/mapper/respaldos13 /respaldos
chmod 0700 /respaldos
echo "Prueba de lectura autorizada en $HOST" >/respaldos/prueba.txt
umount /respaldos
cryptsetup close respaldos13
echo "$HOST P8 cerrado: $(blkid -s TYPE -o value "$disco"); mapeo ausente: $(test ! -e /dev/mapper/respaldos13 && echo si)" | tee /dev/console
cryptsetup open --key-file /etc/ti3062/volumen.key "$disco" respaldos13
mount /dev/mapper/respaldos13 /respaldos
cat /respaldos/prueba.txt
echo "respaldos13 UUID=$(cryptsetup luksUUID "$disco") /etc/ti3062/volumen.key luks" >>/etc/crypttab
echo '/dev/mapper/respaldos13 /respaldos ext4 defaults 0 2' >>/etc/fstab
systemctl daemon-reload
