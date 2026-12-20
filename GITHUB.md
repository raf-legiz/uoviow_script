# Как загрузить UOVIOW с GitHub на сервер

В примерах замени `USER` на свой логин GitHub, `REPO` на название репозитория
(например, `uoviow`).

## Часть 1. Выложить скрипт на GitHub (один раз, с компьютера)

1. На github.com нажми **New repository**, назови его `uoviow`,
   выбери Public или Private, **не** ставь галочки "Add README" и т.п.
2. В папке со скриптом выполни:

```bash
cd uoviow
git init
git add .
git commit -m "UOVIOW: первая версия"
git branch -M main
git remote add origin https://github.com/USER/REPO.git
git push -u origin main
```

GitHub попросит логин и пароль. Вместо пароля нужен **personal access token**:
GitHub -> Settings -> Developer settings -> Personal access tokens.

Если файлы правились в Windows, убедись, что окончания строк не `CRLF`
(иначе на сервере будет ошибка `bad interpreter` или `^M`).
Исправление на сервере: `sed -i 's/\r$//' uoviow.sh lib/*.sh modules/*.sh`.

## Часть 2. Скачать на сервер

Сначала поставь нужные программы:

```bash
sudo apt update && sudo apt install -y git unzip
```

### Способ А. git clone (рекомендуется)

Для публичного репозитория:

```bash
git clone https://github.com/USER/REPO.git
cd REPO
sudo bash uoviow.sh
```

Обновление до новой версии:

```bash
cd REPO
git pull
sudo bash uoviow.sh
```

### Способ Б. Скачать архивом (без git)

Только для публичного репозитория:

```bash
wget https://github.com/USER/REPO/archive/refs/heads/main.zip
unzip main.zip
cd REPO-main
sudo bash uoviow.sh
```

### Способ В. Приватный репозиторий

**Вариант 1: токен (проще).** Создай personal access token с правом чтения
репозитория и клонируй так (при запросе пароля вставь токен):

```bash
git clone https://github.com/USER/REPO.git
```

**Вариант 2: deploy key (безопаснее для сервера).**

```bash
ssh-keygen -t ed25519 -f ~/.ssh/uoviow_deploy -N ""
cat ~/.ssh/uoviow_deploy.pub
```

Скопируй вывод в GitHub: репозиторий -> Settings -> Deploy keys -> Add deploy key
(галочку Write access не ставь). Затем:

```bash
GIT_SSH_COMMAND="ssh -i ~/.ssh/uoviow_deploy -o IdentitiesOnly=yes" \
    git clone git@github.com:USER/REPO.git
```

## Что происходит после запуска

Папка, куда ты склонировал репозиторий, - это только "источник".
При первом запуске скрипт копирует себя в `~/UOVIOW`, где дальше лежат
бэкапы и отчёты. Повторный запуск после `git pull` обновит копию.

## Что нельзя класть в репозиторий

Приватные ключи, пароли, токены, а также папки `backup-uoviow-ne-*` и
`report-*.log` (в бэкапах лежат `/etc/shadow` и другие чувствительные файлы).
В файле `.gitignore` эти шаблоны уже прописаны.
