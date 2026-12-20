#!/usr/bin/env bash
# ============================================================
# modules/ssh_key.sh - пункт 2: добавить SSH-ключ пользователю
# Файл ~/.ssh/authorized_keys создаётся автоматически.
# ============================================================
menu_add_ssh_key() {
    local U home dir file KEY
    read -rp "Для какого пользователя: " U
    id "$U" &>/dev/null || { report "Пользователя $U нет"; return; }

    # Домашняя папка пользователя (не обязательно /home/имя)
    home="$(getent passwd "$U" | cut -d: -f6)"
    dir="$home/.ssh"
    file="$dir/authorized_keys"

    read -rp "Вставь публичный ключ (ssh-ed25519 AAAA...): " KEY

    # Простая проверка: ключ должен начинаться с известного типа
    if ! [[ "$KEY" =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+|sk-ssh-ed25519@openssh\.com)[[:space:]]+[A-Za-z0-9+/=]+ ]]; then
        report "ОШИБКА: это не похоже на публичный SSH-ключ"
        return
    fi

    # Такой ключ уже есть?
    if [ -f "$file" ] && grep -qF -- "$KEY" "$file"; then
        report "ПРОПУСК: этот ключ уже есть в $file"
        return
    fi

    mkdir -p "$dir"
    backup_file "$file"              # бэкап, только если файл уже был

    # Комментарий #UOVIOW допустим и в authorized_keys
    {
        echo "#UOVIOW [$RUN_STAMP]: ключ для входа пользователя $U без пароля"
        echo "$KEY"
    } >> "$file"

    # SSH строго требует такие права, иначе игнорирует ключ
    chmod 700 "$dir"
    chmod 600 "$file"
    chown -R "$U:$U" "$dir"
    report "Ключ добавлен в $file"
}
