#!/usr/bin/env bash
# ============================================================
# modules/sshd_config.sh - пункт 3: правка /etc/ssh/sshd_config
#
# КАК ДОБАВИТЬ СВОЁ ИЗМЕНЕНИЕ:
# скопируй любой блок "change_line" и поменяй три вещи:
#   1) шаблон  - имя параметра в регулярке
#   2) строку  - как параметр должен выглядеть
#   3) пояснение - зачем (попадёт комментарием в файл)
# Один блок = одна строка в файле.
# ============================================================
menu_sshd_config() {
    local F="/etc/ssh/sshd_config"

    # --- БЛОК 1: запрет входа под root ---------------------------
    change_line "$F" \
        '^[#[:space:]]*PermitRootLogin[[:space:]]' \
        'PermitRootLogin no' \
        'Запрещаем вход root по SSH: root - самая частая цель брутфорса.'

    # --- БЛОК 2: отключение входа по паролю ----------------------
    # Опасно без рабочего ключа, поэтому спрашиваем.
    if confirm "Отключить вход по паролю? (ключ уже добавлен и проверен?)"; then
        change_line "$F" \
            '^[#[:space:]]*PasswordAuthentication[[:space:]]' \
            'PasswordAuthentication no' \
            'Вход только по ключу: пароли подбираются, ключи практически нет.'
    else
        report "Пропущено: PasswordAuthentication (по выбору пользователя)"
    fi

    # --- БЛОК 3: смена порта (пример, раскомментируй) -------------
    # change_line "$F" \
    #     '^[#[:space:]]*Port[[:space:]]' \
    #     'Port 2222' \
    #     'Нестандартный порт уменьшает шум от ботов в логах.'

    # --- Проверка конфига ДО перезапуска -------------------------
    if sshd -t; then
        systemctl restart ssh 2>/dev/null || systemctl restart sshd
        report "sshd проверен и перезапущен"
        echo "НЕ закрывай текущую сессию: проверь вход в новом окне!"
    else
        report "ОШИБКА в sshd_config! Восстанови: cp -p $BACKUP_DIR$F $F"
    fi

    # Предупреждение про drop-in конфиги (Ubuntu 22.04+, Debian 12+)
    if ls /etc/ssh/sshd_config.d/*.conf &>/dev/null; then
        echo "Заметка: в /etc/ssh/sshd_config.d/ есть свои файлы настроек."
        echo "Они могут переопределять значения. Проверь: sshd -T | grep -i -E 'permitrootlogin|passwordauth'"
    fi
}
