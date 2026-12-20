#!/usr/bin/env bash
# ============================================================
# modules/user.sh - пункт 1: создать пользователя
# ============================================================
menu_create_user() {
    local U
    read -rp "Имя нового пользователя: " U
    [ -n "$U" ] || { echo "Имя пустое"; return; }

    if id "$U" &>/dev/null; then
        report "Пользователь $U уже существует"
        return
    fi

    # Файлы, которые меняет useradd/adduser (для бэкапа)
    backup_file /etc/passwd
    backup_file /etc/shadow
    backup_file /etc/group

    adduser --gecos "" "$U"          # спросит пароль сам (Debian/Ubuntu)
    if confirm "Дать пользователю $U права sudo?"; then
        usermod -aG sudo "$U"
        report "Создан пользователь $U (группа sudo)"
    else
        report "Создан пользователь $U (без sudo)"
    fi
}
