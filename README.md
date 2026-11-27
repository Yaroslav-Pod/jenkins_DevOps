# LifeDays — CI/CD з Jenkins
Лабораторна робота з дисципліни DevOps і хмарні обчислення

| | |
|---|---|
| Виконав | студент 4 курсу групи 545б Подолянчик Ярослав Олегович |
| Прийняв | к. т. н., доцент каф. 503 Узун Дмитро Дмитрович |
| Заклад | Національний аерокосмічний університет «Харківський авіаційний інститут», 2026 |

## Зміст

- [Мета](#мета)
- [Постановка задачі](#постановка-задачі)
- [Схема стенду](#схема-стенду)
- [Структура репозиторію](#структура-репозиторію)
- [Хід роботи](#хід-роботи)
  - [1. Віртуальні машини та мережа](#1-віртуальні-машини-та-мережа)
  - [2. SSH-доступ](#2-ssh-доступ)
  - [3. Встановлення Jenkins на диспетчері](#3-встановлення-jenkins-на-диспетчері)
  - [4. Агент збирання build-worker](#4-агент-збирання-build-worker)
  - [5. Сервер розгортання deploy-server](#5-сервер-розгортання-deploy-server)
  - [6. Налаштування Jenkins](#6-налаштування-jenkins)
  - [7. Пайплайн і перше розгортання](#7-пайплайн-і-перше-розгортання)
  - [8. Автоматичний запуск після коміту](#8-автоматичний-запуск-після-коміту)
- [Висновки](#висновки)

## Мета

Встановити й налаштувати Jenkins, підключити до нього агент збирання та реалізувати базовий пайплайн, який бере код з GitHub, тестує його, пакує і розгортає на окремому сервері.

## Постановка задачі

Встановити та налаштувати Jenkins за прикладом лекційного матеріалу, реалізувати базовий пайплайн з Jenkins-диспетчером та сервером розгортання. Звіт — скріншоти покрокової реалізації.

## Схема стенду

Три віртуальні машини з Ubuntu Server 24.04 у VirtualBox. Адаптер 1 — NAT Network для інтернету, адаптер 2 — Host-only (192.168.56.0/24) для зв'язку між ВМ і з хост-комп'ютером.

| ВМ | Адреса | Роль |
|---|---|---|
| jenkins-master | 192.168.56.102 | Jenkins-диспетчер, вебінтерфейс на порту 8080 |
| build-worker | 192.168.56.103 | агент Jenkins з міткою `linux-python`, виконує всі етапи пайплайну |
| deploy-server | 192.168.56.104 | сервер розгортання: Gunicorn + Nginx на порту 80 |



## Структура репозиторію

```
.
├── Jenkinsfile             # декларативний пайплайн
├── VERSION                 # версія застосунку
├── app.py, calculator.py   # Flask-застосунок LifeDays
├── templates/, static/     # HTML і CSS
├── tests/                  # тести pytest
├── requirements*.txt       # залежності
├── scripts/deploy.sh       # розгортання релізу на deploy-server
├── config/                 # systemd-служба і конфігурація Nginx
├── setup/                  # скрипти налаштування ВМ і Jenkins
│   ├── master.sh, jenkins-setup.groovy
│   ├── worker.sh
│   └── deploy.sh
└── docs/screenshots/       # скріншоти
```

## Хід роботи

### 1. Віртуальні машини та мережа

На кожній ВМ другий адаптер переведено в режим Host-only.

![Рис. 1 – Адаптер Host-only у налаштуваннях ВМ](docs/screenshots/01_hostonly_adapter.jpg)

*Рис. 1 – Адаптер Host-only у налаштуваннях ВМ*

Статичні адреси задано через netplan:

```yaml
network:
  version: 2
  ethernets:
    enp0s8:
      addresses: [192.168.56.102/24]
```

```bash
sudo netplan apply
ip -br a
ping -c 2 192.168.56.1
```

![Рис. 2 – Мережа jenkins-master](docs/screenshots/02_master_network.jpg)

*Рис. 2 – Мережа jenkins-master*

![Рис. 3 – Мережа deploy-server](docs/screenshots/03_deploy_network.jpg)

*Рис. 3 – Мережа deploy-server*

### 2. SSH-доступ

На ВМ встановлено OpenSSH-сервер.


![Рис. 4 – Встановлення OpenSSH](docs/screenshots/04_openssh_install.png)

*Рис. 4 – Встановлення OpenSSH*

![Рис. 5 – Служба ssh](docs/screenshots/05_openssh_status.png)

*Рис. 5 – Служба ssh*

Далі вся робота з ВМ іде з хост-комп'ютера через MobaXterm.

![Рис. 6 – SSH-сесія в MobaXterm](docs/screenshots/06_moba_session.jpg)

*Рис. 6 – SSH-сесія в MobaXterm*

Для зв'язку між ВМ на jenkins-master створено ключ `~/.ssh/id_ed25519`, а його публічну частину додано в `authorized_keys` на build-worker і deploy-server. Цим ключем Jenkins підключається до агента і розгортає застосунок.

### 3. Встановлення Jenkins на диспетчері

Jenkins потребує Java


![Рис. 7 – Встановлення Java](docs/screenshots/07_java_install.png)

*Рис. 7 – Встановлення Java*

Jenkins встановлено з офіційного репозиторію.

![Рис. 8 – Підключення репозиторію і встановлення Jenkins](docs/screenshots/08_jenkins_repo_install.png)

*Рис. 8 – Підключення репозиторію і встановлення Jenkins*

![Рис. 9 – Служба jenkins запущена](docs/screenshots/09_jenkins_status.png)

*Рис. 9 – Служба jenkins запущена*

Перше налаштування робиться в браузері на `http://192.168.56.102:8080`

![Рис. 10 – Вибір плагінів](docs/screenshots/10_jenkins_customize.png)

*Рис. 10 – Вибір плагінів*

![Рис. 11 – Встановлення плагінів](docs/screenshots/11_jenkins_plugins_install.png)

*Рис. 11 – Встановлення плагінів*

![Рис. 12 – Створення адміністратора](docs/screenshots/12_jenkins_admin_user.png)

*Рис. 12 – Створення адміністратора*

### 4. Агент збирання build-worker

На агенті потрібні Java (на ній працює процес агента Jenkins), Python з venv, git і curl. Ще в known_hosts додано ключ хоста deploy-server, бо пайплайн підключається до нього в неінтерактивному режимі. Усе це робить [setup/worker.sh](setup/worker.sh).


![Рис. 13 – Налаштування build-worker](docs/screenshots/13_worker_setup.jpg)

*Рис. 13 – Налаштування build-worker*

### 5. Сервер розгортання deploy-server

На сервері розгортання встановлено Nginx і Python, створено користувача `deploy`, каталоги, службу `lifedays.service` (Gunicorn) і проксі Nginx з порту 80. Через sudo користувач `deploy` може лише перезапускати цю службу.

![Рис. 14 – Налаштування deploy-server](docs/screenshots/14_deploy_setup.jpg)

*Рис. 14 – Налаштування deploy-server*

### 6. Налаштування Jenkins

Скрипт [setup/master.sh](setup/master.sh) доставляє плагіни Git, SSH Agent, SSH Build Agents і Pipeline: Stage View, створює ключ для GitHub, а через [jenkins-setup.groovy](setup/jenkins-setup.groovy) додає облікові дані, агент і задачу.

```bash
sudo bash master.sh
```

![Рис. 15 – Налаштування jenkins-master](docs/screenshots/15_master_setup.jpg)

*Рис. 15 – Налаштування jenkins-master*

Публічний ключ `github_jenkins.pub` додано в репозиторій як Deploy key, після чого перевірено доступ з jenkins-master.

![Рис. 16 – Deploy key у GitHub](docs/screenshots/16_github_deploy_key.png)

*Рис. 16 – Deploy key у GitHub*

![Рис. 17 – Перевірка доступу до GitHub](docs/screenshots/17_github_ssh_check.png)

*Рис. 17 – Перевірка доступу до GitHub*

Облікові дані: `worker-ssh` — підключення до агента, `deploy-ssh` — розгортання від користувача `deploy`, `github-ssh` — доступ до репозиторію.

![Рис. 18 – Облікові дані](docs/screenshots/18_credentials.png)

*Рис. 18 – Облікові дані*

Агент build-worker підключено по SSH з міткою `linux-python`, у нього 2 виконавці.

![Рис. 19 – Вузли Jenkins](docs/screenshots/19_nodes.png)

*Рис. 19 – Вузли Jenkins*

![Рис. 20 – Встановлені плагіни](docs/screenshots/20_plugins_installed.png)

*Рис. 20 – Встановлені плагіни*

Задача `lifedays-pipeline` має тип Pipeline. Паралельні збірки заборонено, репозиторій опитується кожні 2 хвилини, `Jenkinsfile` береться з гілки `main`.

![Рис. 21 – Загальні налаштування задачі](docs/screenshots/21_job_general.png)

*Рис. 21 – Загальні налаштування задачі*

![Рис. 22 – Тригер «Опитувати SCM»](docs/screenshots/22_job_triggers.png)

*Рис. 22 – Тригер «Опитувати SCM»*

![Рис. 23 – Pipeline script from SCM](docs/screenshots/23_job_pipeline_scm.png)

*Рис. 23 – Pipeline script from SCM*

### 7. Пайплайн і перше розгортання

[Jenkinsfile](Jenkinsfile) виконується на агенті з міткою `linux-python` і має шість етапів:

| Етап | Що робить |
|---|---|
| Checkout | чистить робочий каталог і забирає код з GitHub |
| Dependencies | створює venv і ставить залежності |
| Tests | запускає pytest, результати публікує JUnit |
| Package | пакує застосунок у `dist/lifedays.tar.gz` і зберігає як артефакт |
| Deploy | копіює архів на deploy-server і запускає там [scripts/deploy.sh](scripts/deploy.sh) |
| Smoke test | перевіряє `/health` і головну сторінку |

`deploy.sh` розпаковує реліз у `/opt/lifedays/releases/<номер збірки>`, ставить залежності, перемикає посилання `current` і перезапускає службу. Якщо після перезапуску `/health` не відповідає, повертається попередній реліз.

Першу збірку запущено вручну, усі етапи пройшли.

![Рис. 24 – Stage View першої успішної збірки](docs/screenshots/24_stage_view_build4.png)

*Рис. 24 – Stage View першої успішної збірки*

![Рис. 25 – Кінець журналу збірки](docs/screenshots/25_console_build4.png)

*Рис. 25 – Кінець журналу збірки*

![Рис. 26 – Результати тестів: 11 з 11](docs/screenshots/26_tests_build4.png)

*Рис. 26 – Результати тестів: 11 з 11*

![Рис. 27 – Збірка з артефактом lifedays.tar.gz](docs/screenshots/27_build4.png)

*Рис. 27 – Збірка з артефактом lifedays.tar.gz*

Застосунок доступний на deploy-server у версії 1.0.0.

![Рис. 28 – /health, версія 1.0.0](docs/screenshots/28_health_v100.png)

*Рис. 28 – /health, версія 1.0.0*

![Рис. 29 – LifeDays у браузері](docs/screenshots/29_site_v100.png)

*Рис. 29 – LifeDays у браузері*

### 8. Автоматичний запуск після коміту

Версію змінено на 1.0.1 і відправлено на GitHub.

```powershell
Set-Content VERSION "1.0.1"
git commit -am "bump version 1.0.1"
git push
```

![Рис. 30 – Коміт і push](docs/screenshots/30_git_push.png)

*Рис. 30 – Коміт і push*

Під час опитування Jenkins сам знайшов зміну і запустив збірку #5

![Рис. 31 – Збірка, запущена зміною в SCM](docs/screenshots/31_build5_scm.png)

*Рис. 31 – Збірка, запущена зміною в SCM*

![Рис. 32 – Stage View зі збіркою #5](docs/screenshots/32_stage_view_build5.png)

*Рис. 32 – Stage View зі збіркою #5*

![Рис. 33 – Журнал збірки #5](docs/screenshots/33_console_build5.png)

*Рис. 33 – Журнал збірки #5*

На сервері тепер версія 1.0.1.

![Рис. 34 – /health, версія 1.0.1](docs/screenshots/34_health_v101.png)

*Рис. 34 – /health, версія 1.0.1*

![Рис. 35 – LifeDays 1.0.1](docs/screenshots/35_site_v101.png)

*Рис. 35 – LifeDays 1.0.1*

## Висновки

Розгорнуто стенд із трьох ВМ: Jenkins-диспетчер, агент збирання і сервер розгортання. Диспетчер сам збірки не виконує, а передає їх агенту build-worker по SSH. Пайплайн з `Jenkinsfile` забирає код з GitHub, проганяє тести, пакує застосунок і розгортає його на deploy-server через SSH від окремого користувача з обмеженими правами. Після push у репозиторій Jenkins сам запускає збірку, і нова версія з'являється на сервері без ручних дій.
