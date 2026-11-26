#!/usr/bin/env bash
# Налаштування агента Jenkins (build-worker, 192.168.56.103). Запуск: sudo bash worker.sh
set -euxo pipefail
# клон deploy-server: новий machine-id, щоб DHCP у NAT-мережі видав іншу адресу
rm -f /etc/machine-id /var/lib/dbus/machine-id
systemd-machine-id-setup
netplan apply
sleep 5
# сервер Apache, що лишився від клону, агенту не потрібен
systemctl disable --now apache2 2>/dev/null || true
apt-get purge -y apache2 apache2-utils apache2-bin 2>/dev/null || true
apt-get update
apt-get install -y openjdk-21-jre-headless python3 python3-venv git curl openssh-client
# робочий каталог агента
install -d -o student -g student /home/student/jenkins
# ключ хоста deploy-сервера, щоб scp/ssh у Jenkinsfile працювали з BatchMode=yes
install -d -m 700 -o student -g student /home/student/.ssh
ssh-keyscan -H 192.168.56.104 >> /home/student/.ssh/known_hosts
chown student:student /home/student/.ssh/known_hosts
java -version
python3 --version
git --version
