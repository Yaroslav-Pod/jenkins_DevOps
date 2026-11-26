#!/usr/bin/env bash
# Налаштування Jenkins-диспетчера (jenkins-master, 192.168.56.102).
# Запуск: sudo bash master.sh [git@github.com:<user>/<repo>.git]
set -euxo pipefail
REPO_URL=${1:-git@github.com:Yaroslav-Pod/jenkins_DevOps.git}
JH=/var/lib/jenkins
HERE=$(cd "$(dirname "$0")" && pwd)

apt-get update
apt-get install -y git curl

# 1. Плагіни з усіма залежностями (Git, SSH Agent, SSH Build Agents, Pipeline)
JPM_URL=$(curl -fsSL https://api.github.com/repos/jenkinsci/plugin-installation-manager-tool/releases/latest \
  | grep -o 'https://[^"]*/jenkins-plugin-manager-[0-9.]*\.jar' | head -1)
curl -fsSL -o /tmp/jenkins-plugin-manager.jar "$JPM_URL"
sudo -u jenkins java -jar /tmp/jenkins-plugin-manager.jar \
  --war /usr/share/java/jenkins.war --plugin-download-directory "$JH/plugins" \
  --plugins git ssh-agent ssh-slaves junit workflow-aggregator pipeline-stage-view

# 2. Ключі: id_ed25519 (вже дозволений на worker і deploy) та окремий ключ для GitHub
sudo -u student test -f /home/student/.ssh/github_jenkins || \
  sudo -u student ssh-keygen -t ed25519 -N '' -C jenkins@jenkins-master -f /home/student/.ssh/github_jenkins
install -d -o jenkins -g jenkins -m 700 "$JH/init-keys"
install -o jenkins -g jenkins -m 600 /home/student/.ssh/id_ed25519 "$JH/init-keys/id_ed25519"
install -o jenkins -g jenkins -m 600 /home/student/.ssh/github_jenkins "$JH/init-keys/github_jenkins"
echo "$REPO_URL" > "$JH/init-keys/repo_url"
chown jenkins:jenkins "$JH/init-keys/repo_url"

# 3. Groovy-скрипт ініціалізації: облікові дані, агент, задача
install -d -o jenkins -g jenkins "$JH/init.groovy.d"
install -o jenkins -g jenkins -m 644 "$HERE/jenkins-setup.groovy" "$JH/init.groovy.d/jenkins-setup.groovy"
systemctl restart jenkins
for i in $(seq 1 60); do curl -fs -o /dev/null http://127.0.0.1:8080/login && break; sleep 5; done
sleep 15
rm -f "$JH/init.groovy.d/jenkins-setup.groovy"
journalctl -u jenkins --since "-10 min" --no-pager | grep 'jenkins-setup' || true

echo '=== Публічний ключ для GitHub (Settings -> Deploy keys):'
cat /home/student/.ssh/github_jenkins.pub
