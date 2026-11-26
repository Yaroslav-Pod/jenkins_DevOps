#!/usr/bin/env bash
# Налаштування deploy-сервера (192.168.56.104). Запуск: sudo bash deploy.sh
# Конфігурації відповідають файлам config/lifedays.service і config/nginx.conf репозиторію.
set -euxo pipefail
# Apache з попередньої роботи займає порт 80 — замінюємо його на Nginx
systemctl disable --now apache2 2>/dev/null || true
apt-get purge -y apache2 apache2-utils apache2-bin 2>/dev/null || true
apt-get update
apt-get install -y nginx python3 python3-venv curl
# користувач deploy, від якого Jenkins розгортає застосунок
id deploy >/dev/null 2>&1 || useradd -m -s /bin/bash deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
# доступ за ключем jenkins-master (той самий публічний ключ, що вже дозволений для student)
cp /home/student/.ssh/authorized_keys /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys
# каталоги релізів
install -d -o deploy -g deploy /opt/lifedays /opt/lifedays/incoming /opt/lifedays/releases
# systemd-служба Gunicorn
cat > /etc/systemd/system/lifedays.service <<'UNIT'
[Unit]
Description=LifeDays web application
After=network.target
[Service]
User=deploy
Group=deploy
WorkingDirectory=/opt/lifedays/current
ExecStart=/opt/lifedays/current/.venv/bin/gunicorn --workers 2 --bind 127.0.0.1:8000 app:app
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable lifedays.service
# Nginx як зворотний проксі на 127.0.0.1:8000
cat > /etc/nginx/sites-available/lifedays <<'NGINX'
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 4k;
    access_log off;
    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
NGINX
ln -sfn /etc/nginx/sites-available/lifedays /etc/nginx/sites-enabled/lifedays
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable --now nginx
systemctl reload nginx
# deploy може без пароля лише перезапускати службу lifedays
echo 'deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart lifedays.service' > /etc/sudoers.d/lifedays
chmod 440 /etc/sudoers.d/lifedays
visudo -cf /etc/sudoers.d/lifedays
ls -la /opt/lifedays
