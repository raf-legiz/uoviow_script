#!/usr/bin/env bash
# ============================================================
# UOVIOW - простой скрипт первичной настройки сервера
# Главный файл: только подготовка и меню.
# Вся логика лежит рядом:
#   lib/common.sh            - отчёт, бэкап, change_line
#   modules/user.sh          - пункт 1: создать пользователя
#   modules/ssh_key.sh       - пункт 2: добавить SSH-ключ
#   modules/sshd_config.sh   - пункт 3: правка sshd_config
# Запуск: sudo bash uoviow.sh
# ============================================================

# Папка, где лежит ЭТОТ файл (readlink -f раскрывает симлинки)
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

[ "$EUID" -eq 0 ] || { echo "Запусти от root: sudo bash $0"; exit 1; }

# --- Общие переменные (используются во всех файлах) ----------
BASE_DIR="$HOME/UOVIOW"                      # рабочая папка
RUN_STAMP="$(date +%Y-%m-%d-%H-%M-%S)"       # метка запуска, всё через тире
BACKUP_DIR="$BASE_DIR/backup-uoviow-ne-$RUN_STAMP"
REPORT="$BASE_DIR/report-$RUN_STAMP.log"
mkdir -p "$BASE_DIR"

# --- Подключаем файлы ----------------------------------------
source "$SCRIPT_DIR/lib/common.sh"
for module in "$SCRIPT_DIR"/modules/*.sh; do
    source "$module"
done

# --- Копируем сам скрипт в ~/UOVIOW (если запущен из другого места)
if [ "$SCRIPT_DIR" != "$BASE_DIR" ]; then
    cp -rp "$SCRIPT_DIR/uoviow.sh" "$SCRIPT_DIR/lib" "$SCRIPT_DIR/modules" "$BASE_DIR/"
    report "Скрипт скопирован в $BASE_DIR (дальше запускай оттуда)"
fi

# --- Меню ----------------------------------------------------
while true; do
    echo
    echo "===== UOVIOW ====="
    echo "1. Создать пользователя"
    echo "2. Добавить SSH-ключ пользователю"
    echo "3. Редактировать sshd_config"
    echo "0. Выход"
    read -rp "Выбор: " CHOICE
    case "$CHOICE" in
        1) menu_create_user ;;
        2) menu_add_ssh_key ;;
        3) menu_sshd_config ;;
        0) report "Выход. Отчёт: $REPORT"; exit 0 ;;
        *) echo "Нет такого пункта" ;;
    esac
done
