# ДЗ 3. Сквозной пайплайн

[GitHub Actions](https://github.com/pomidorka281/pipeline-lab-students/actions) · [Образы GHCR](https://github.com/pomidorka281/pipeline-lab-students/pkgs/container/pipeline-lab-students) · [Workflow](.github/workflows/ci.yml)

## Занятие 1

1. [Репозиторий после первого пуша](lesson1/repository.png).
2. Локально в терминале прошли Ruff и все три теста. Flask ответил на `/` и `/health`. [Вывод команд](lesson1/local-result.txt) · [Скриншот терминала](lesson1/local-result.png).
3. GitHub Actions запустил lint и тесты, затем в отдельной джобе собрал образ. [Первый зелёный прогон](lesson1/ci-lint-test.png).
4. Trivy обнаружил 9 критических уязвимостей в образе на `python:3.8-slim`. Перешёл на `python:3.12-slim-trixie` и обновил установленные системные пакеты средствами Debian. [Упавший прогон](lesson1/trivy-failed.png) · [Зелёный прогон](lesson1/trivy-passed.png) · [Dockerfile](app/Dockerfile).
5. GHCR публикует образ с тегом `latest` и тегом коммита. [Публичный пакет](lesson1/ghcr.png).

6. На временном GitHub Runner настроил remote `docker-ghcr` с токенной аутентификацией и virtual `docker`. Публичный GHCR выдаёт токен на чтение образа без личного PAT. В кэше JCR появился манифест `latest`. [Состояние JCR](lesson1/jcr-health.png) · [Документация JFrog](https://jfrog.com/help/r/artifactory-what-it-looks-like-a-ghcr-io-repository-in-artifactory).
7. Compose запустил скачанный через JCR образ. `curl` показал версию `ba75b76d26086e4c87e0d5119140c8faa76fbe60`, а `docker compose ps` — работающий контейнер. [Вывод команд](lesson1/deploy-result.txt).

## Занятие 2

### 1. Кэш

В шаге `setup-python` заданы `cache: pip` и `cache-dependency-path: app/requirements-dev.txt`. Buildx использует `cache-from: type=gha` и `cache-to: type=gha,mode=max`. Сборка загружает образ в локальное хранилище раннера, после Trivy тот же образ публикуется командой `docker push`.

[Холодный кэш — 61 секунда](lesson2/task01-cache/cache-cold.png) · [Тёплый кэш — 42 секунды](lesson2/task01-cache/cache-warm.png). Второй прогон использовал сохранённые pip-зависимости и слои BuildKit, поэтому занял меньше времени.

### 2. Версия из Git-тега

Workflow запускается при пуше в `main` и при пуше тегов `v*`. `docker/metadata-action` присваивает сборкам main теги `sha-<полный хэш>` и `latest`, релизам — семвер без `v`. В `APP_VERSION` передаётся хэш для ветки и семвер для релиза. Для `v0.1.0` опубликован образ `0.1.0`. Образ скачан через virtual-репозиторий Artifactory, и `curl` показал версию `0.1.0`. [Теги GHCR](lesson2/task02-tag-version/ghcr-tags.png) · [Вывод Artifactory и curl](lesson2/task02-tag-version/result.txt) · [Прогон релиза](https://github.com/pomidorka281/pipeline-lab-students/actions/runs/49622641930).

Параллельные прогоны main и `v0.2.0` сначала опубликовали разные версии под одним SHA-тегом, что обнаружил smoke-тест main. После исправления smoke проверяет `sha-<хэш>` для ветки и конкретный семвер для релиза. [Обнаруженная гонка](https://github.com/pomidorka281/pipeline-lab-students/actions/runs/49622875366) · [Исправленный прогон main](https://github.com/pomidorka281/pipeline-lab-students/actions/runs/49623586528).

### 3. Trivy и HIGH

Для многих HIGH-находок дистрибутив ещё не выпустил исправленный пакет. Обновление через APT в таком случае оставит уязвимость, пока поддерживающая команда не опубликует исправление. `ignore-unfixed` убирает такие строки из блокирующего отчёта, а находка с новым исправлением снова будет проверяться. Например, у `util-linux` в строке CVE-2026-76642 был статус `affected`, поле версии исправления было пустым. В отдельном прогоне без обновления пакетов Trivy нашёл 9 исправимых HIGH. В том числе CVE-2026-136270 в `libc-bin` версии `2.41-12+deb13u5`. Исправление поставлено через APT в версии `2.41-12+deb13u6`. После обновления пакетов и применения фильтра зелёный прогон не показал блокирующих CVE.

[Строгий скан до фильтрации](lesson2/task03-trivyignore/high-failed.png) · [Исправимые HIGH до обновления Debian](lesson2/task03-trivyignore/base-fixed-cves.png) · [Зелёный скан после фильтрации](lesson2/task03-trivyignore/high-passed.png) · [Комментарий к политике исключений](.trivyignore).

### 4. Сломанный workflow

- Ошибка разбора YAML → выровнял отступ шага Ruff в списке `steps`.
- Docker отклонил `DEMO-APP` → подставил имя образа в нижнем регистре.
- GHCR отклонил публикацию → добавил авторизацию через `docker/login-action` с `GITHUB_TOKEN`.

[Зелёный прогон после трёх исправлений](lesson2/task04-broken-pipeline/result.png). Учебный workflow удалён из ветки `lab-broken`.

### 5. Smoke-тест

Джоба `smoke` скачивает только что опубликованный образ, ждёт запуска контейнера, проверяет HTTP-статус и JSON `/health` и сравнивает `version` с ожидаемым значением. Когда `/health` временно возвращал 500, lint, тесты и Docker-джоба прошли, а smoke завершился с кодом 22.

[HTTP 500 в Actions](lesson2/task05-smoke-test/failed.png) · [Зелёный smoke в Actions](lesson2/task05-smoke-test/passed.png) · [Локальный вывод из терминала](lesson2/task05-smoke-test/result.txt).

### 6. Promotion

Promotion копирует проверенный бинарный образ из staging в release. Дайджест сохранённого артефакта связывает проверку и деплой. Параметр `--source-tag` выбирает версию, а `--copy` сохраняет её в staging для повторной проверки. Проверил promotion `0.1.0`, список файлов в release и ответ контейнера. [Вывод promotion и поиска](lesson2/task06-promotion/result.txt) · [Compose для release](docker-compose.deploy.yml).

### 7. Откат

При откате Compose получает прошлую версию через `DEPLOY_VERSION`. Серверу не нужно пересобирать образ и заново скачивать зависимости сборки, которые к тому моменту могли измениться или стать недоступными. `latest` меняется при пушах в main, поэтому для отката использую сохранённый тег релиза.

На стенде Artifactory promotion и деплой `0.2.0` заняли 13 секунд, откат к `0.1.0` — 12 секунд. Ответ `/` после отката снова показал `0.1.0`. Отдельно в терминале проверил локальный деплой из GHCR. [Команды и вывод Artifactory](lesson2/task07-rollback/result.txt) · [Локальный вывод](lesson2/task07-rollback/local-ghcr.txt) · [Скриншот терминала](lesson2/task07-rollback/local-ghcr.png).

### 8. Полный цикл

Обе версии прошли через кэш, staging и release Artifactory. Compose запустил `1.0.0`, затем `1.0.1` и вернулся к `1.0.0` за 12 секунд. После отката `/health` вернул `{"status":"ok"}`, `/` показал `1.0.0`, Compose показал контейнер в состоянии `Up`. [Полный вывод](lesson2/task08-full-cycle/result.txt) · [Зелёный прогон JCR](lesson2/task08-full-cycle/jcr-green.png).

- [В main остался один workflow](lesson2/task08-full-cycle/workflows.png).
- [Комментарий в .trivyignore](lesson2/task08-full-cycle/trivyignore.png).
- [Зелёный main](lesson2/task08-full-cycle/main.png) · [Зелёный v1.0.0](lesson2/task08-full-cycle/tag-1.0.0.png) · [Зелёный v1.0.1](lesson2/task08-full-cycle/tag-1.0.1.png).
- [Compose использует release-репозиторий](lesson2/task08-full-cycle/deploy-compose.png).
- [Откат к 1.0.0 за 12 секунд](lesson2/task08-full-cycle/rollback.png).
