# Конфигурация виртуальной машины devops-vm

Студент: Асаков Вячеслав, ЭФБО-08-24. Вариант КР2: 2.

## 1. Параметры машины
VirtualBox, Ubuntu Server 24.04.4 LTS (не minimized), RAM 2048 МБ, 2 CPU,
динамический диск VDI 25 ГБ. Образ проверен по SHA256SUMS Ubuntu.
VM и ISO размещены на диске D: в vm-assets, поскольку C: почти заполнен.

## 2. Сетевые интерфейсы
- enp0s3: NAT, DHCP, обычно 10.0.2.15/24; выход в Интернет.
- enp0s8: Host-only, статический 192.168.56.101/24; доступ с Windows.
- Интерфейс Windows VirtualBox Host-Only Ethernet Adapter: 192.168.56.1/24.
- Шлюз и DNS назначаются только адаптером NAT.

## 3. Правило проброса портов
До hardening: TCP 127.0.0.1:2222 -> VM:22.
После hardening: TCP 127.0.0.1:2222 -> VM:2222.
В hosts Windows: `192.168.56.101 devops.local notes.devops.local`.
Локальные имена из hosts обрабатывает NSS/системный резолвер; dig запрашивает DNS
и не обязан показывать запись из hosts.

## 4. Учётные записи
student: исходная учётная запись установщика, группа sudo; после hardening SSH не разрешён.
devops: отдельный администратор, группы sudo и (после ПР7) docker; вход Ed25519.
Пароль для sudo и закрытый ключ хранятся вне репозитория в локальном vm-assets.
На VM каталог ~/.ssh имеет права 700, authorized_keys 600, владелец devops.
Группа docker эквивалентна административному доступу к VM.

## 5. Служба SSH
Содержимое `config/99-hardening.conf` устанавливается в `/etc/ssh/sshd_config.d/99-hardening.conf`.
До изменения сохранить `/etc/ssh/sshd_config.backup`. В конфликтующем
50-cloud-init.conf закомментировать PasswordAuthentication (первое значение имеет приоритет).
Проверить `sudo sshd -t` и `sudo sshd -T`.
Отключить `ssh.socket`, включить `ssh.service`, перезапустить ssh и проверить `ss -tlnp`.
Не закрывать рабочую SSH-сессию до успешного подключения по ключу в новой.

## 6. Правила межсетевого экрана
```
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 2222/tcp comment SSH
sudo ufw allow 80/tcp comment HTTP
sudo ufw allow 443/tcp comment HTTPS
sudo ufw --force enable
sudo ufw delete allow 2222/tcp
sudo ufw limit 2222/tcp comment 'SSH rate-limited'
sudo ufw logging medium
```
Разрешение SSH создаётся до активации. Порты контейнеров не открываются в UFW.

## 7. Снимки состояния
01-clean-install: установленная и обновлённая Ubuntu, до отдельной учётной записи.
02-ssh-key: devops создан, вход по ключу проверен.
03-ssh-hardened: порт 2222, вход root и по паролю запрещён.
04-nginx-https: Nginx и статический HTTPS-ресурс.
05-docker-compose: приложение с PostgreSQL за Nginx.
06-before-kr2: перед КР2, правила UFW зафиксированы.
07-kr2: Flask + Redis доступны через отдельный HTTPS-ресурс.

## 8. Веб-сервер
Пакеты: nginx, rsync, openssl. Служба nginx включена в автозагрузку.
Конфигурация: `/etc/nginx/sites-available/devops-site`, ссылка в sites-enabled.
Стандартный ресурс default отключён. Каталог `/var/www/devops-site` принадлежит devops,
права каталогов 755, файлов 644: www-data читает, но не изменяет содержимое.
Ключ `/etc/ssl/private/devops.key`: root:root, 600. Сертификат
`/etc/ssl/certs/devops.crt`: root:root, 644, 365 дней, SAN DNS:devops.local.
```
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/ssl/private/devops.key -out /etc/ssl/certs/devops.crt \
  -subj '/CN=devops.local' -addext 'subjectAltName=DNS:devops.local'
sudo chmod 600 /etc/ssl/private/devops.key
sudo nginx -t && sudo systemctl reload nginx
```
Конфигурация в `config/nginx/devops-site`. Применять после `nginx -t`.
Деплой: `scripts/deploy.sh [--dry-run]`, только из чистого Git checkout;
`DEPLOY_CA`, `DEPLOY_SSH` позволяют задать сертификат и SSH-конфигурацию.

## 9. Docker и приложения
Docker Engine 29.10.2 установлен из официального apt-репозитория Docker; плагин Compose 5.8.1 (docker compose).
ПР7: ~/app, python:3.12-slim, postgres:16-alpine, сеть backend, том db_data,
порт 127.0.0.1:5000, Nginx /app/ удаляет префикс перед проксированием.
КР2: ~/kr2, python:3.12-slim, redis:7-alpine, сеть backend, том redis_data,
порт 127.0.0.1:8002; notes.devops.local, отдельный сертификат kr2.crt с SAN.
Секреты генерируются на сервере, .env имеет права 600, не попадает в Git/образ.
У всех сервисов restart: unless-stopped; зависимости проверяются healthcheck.
Перед КР2: `sudo ufw status numbered > ~/ufw-before-kr2.txt`.
Проверка: `scripts/audit.sh`, код 0. Доказательства находятся в practice_05..07/evidence.
