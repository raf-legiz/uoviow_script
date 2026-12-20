# ============================================================
# modules/sshd_config.sh - пункт 3: усиление защиты sshd
#
# Файл подключается из uoviow.sh, поэтому здесь определяются функции,
# но меню вызывается только из главного цикла. Общие функции report,
# backup_file, confirm и change_line предоставляет lib/common.sh.
#
# Для добавления настройки используй sshd_set ПАРАМЕТР ЗНАЧЕНИЕ "зачем":
#   sshd_set MaxSessions 5 "Ограничиваем число сессий на соединение."
# Функция сохраняет исходный файл, помечает правку #UOVIOW, очищает
# конфликтующие глобальные значения в sshd_config.d и проверяет итог
# командой sshd -T до того, как изменение считается успешным.
# ============================================================

# Желаемые значения сверяются с эффективной конфигурацией sshd -T.
_SSHD_DESIRED=()

# ------------------------------------------------------------
# _sshd_neutralize_dropins ПАРАМЕТР ЗНАЧЕНИЕ ПОЯСНЕНИЕ
#
# sshd использует первое встретившееся значение параметра. На Debian и
# Ubuntu Include sshd_config.d обычно стоит в начале основного файла,
# поэтому более ранняя настройка в *.conf может перекрыть нашу правку.
# Здесь отключаются только конфликтующие глобальные директивы; секции
# Match не трогаем, потому что они задают отдельные правила для условий.
# Существующий файл резервируется до записи; новые конфиги не создаются.
# ------------------------------------------------------------
_sshd_neutralize_dropins() {
    local key="$1" value="$2" reason="$3"
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"
    local dir; dir="$(dirname "$F")/sshd_config.d"
    [ -d "$dir" ] || return 0

    local f tmp comment
    comment="#UOVIOW [$RUN_STAMP]: $reason (конфликт глобальной настройки: sshd использует первое значение, а Include читается раньше основного файла)"
    for f in "$dir"/*.conf; do
        [ -f "$f" ] || continue
        tmp="$(mktemp)" || { report "ОШИБКА: не удалось создать временный файл для $f"; return 1; }

        # Передаём значения через окружение: так awk не интерпретирует
        # пробелы, кавычки и обратные слэши из пояснения как код/аргументы.
        if ! C="$comment" K="$key" V="$key $value" awk '
            BEGIN {
                key = tolower(ENVIRON["K"])
                want = tolower(ENVIRON["V"])
                gsub(/[ \t]+/, " ", want)
                sub(/^ /, "", want)
                sub(/ $/, "", want)
            }
            {
                original = $0
                line = tolower($0)
                sub(/^[ \t]+/, "", line)
                gsub(/[ \t]+/, " ", line)
                sub(/ $/, "", line)
            }
            line ~ /^match[ \t]/ { in_match = 1 }
            !in_match && line !~ /^#/ && line ~ ("^" key "([ \t=]|$)") {
                sub(/=/, " ", line)
                gsub(/[ \t]+/, " ", line)
                if (line != want) {
                    print ENVIRON["C"]
                    print "#UOVIOW-ОТКЛЮЧЕНО: " original
                    next
                }
            }
            { print original }
        ' "$f" > "$tmp"; then
            rm -f "$tmp"
            report "ОШИБКА: не удалось обработать $f"
            return 1
        fi

        if ! cmp -s "$f" "$tmp"; then
            backup_file "$f" || { rm -f "$tmp"; return 1; }
            if ! cat "$tmp" > "$f"; then
                rm -f "$tmp"
                report "ОШИБКА: не удалось записать $f"
                return 1
            fi
            report "ОТКЛЮЧЕНО в $f: конфликтующая глобальная настройка $key"
        fi
        rm -f "$tmp"
    done
}

# ------------------------------------------------------------
# _sshd_single_main_directive ПАРАМЕТР ЗНАЧЕНИЕ ПОЯСНЕНИЕ
#
# Имена параметров sshd регистронезависимы, но change_line ищет
# регистрозависимо. После change_line этот проход оставляет ровно одно
# нужное глобальное значение и комментирует конкурирующие директивы
# независимо от регистра. Это важно и для Port (sshd может слушать
# несколько портов), и для остальных параметров (первое значение побеждает).
# Строки внутри Match не изменяются.
# ------------------------------------------------------------
_sshd_single_main_directive() {
    local key="$1" value="$2" reason="$3"
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"
    local tmp comment
    tmp="$(mktemp)" || { report "ОШИБКА: не удалось создать временный файл для $F"; return 1; }
    comment="#UOVIOW [$RUN_STAMP]: $reason (устраняется конфликтующая глобальная директива)"

    if ! C="$comment" K="$key" V="$key $value" awk '
        BEGIN {
            key = tolower(ENVIRON["K"])
            want = tolower(ENVIRON["V"])
            gsub(/[ \t]+/, " ", want)
        }
        {
            original = $0
            line = tolower($0)
            sub(/^[ \t]+/, "", line)
            gsub(/[ \t]+/, " ", line)
            sub(/ $/, "", line)
        }
        line ~ /^match[ \t]/ { in_match = 1 }
        !in_match && line !~ /^#/ && line ~ ("^" key "([ \t=]|$)") {
            sub(/=/, " ", line)
            gsub(/[ \t]+/, " ", line)
            if (line == want) {
                if (!kept) {
                    kept = 1
                    print original
                    next
                }
            }
            print ENVIRON["C"]
            print "#UOVIOW-ОТКЛЮЧЕНО: " original
            next
        }
        { print original }
    ' "$F" > "$tmp"; then
        rm -f "$tmp"
        report "ОШИБКА: не удалось проверить директивы Port в $F"
        return 1
    fi

    if ! cmp -s "$F" "$tmp"; then
        backup_file "$F" || { rm -f "$tmp"; return 1; }
        if ! cat "$tmp" > "$F"; then
            rm -f "$tmp"
            report "ОШИБКА: не удалось записать $F"
            return 1
        fi
        report "ОТКЛЮЧЕНЫ конфликтующие глобальные директивы $key в $F"
    fi
    rm -f "$tmp"
}

# ------------------------------------------------------------
# sshd_set ПАРАМЕТР ЗНАЧЕНИЕ ПОЯСНЕНИЕ
#
# change_line сохраняет стиль проекта: бэкап, комментарий с причиной,
# сохранение старой строки и вставка перед первой секцией Match.
# Для Port отдельно убираются дубли в главном файле; далее чистятся
# конфликтующие глобальные значения из drop-in файлов.
# ------------------------------------------------------------
sshd_set() {
    local key="$1" value="$2" reason="$3"
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"

    change_line "$F" \
        "^[#[:space:]]*${key}([[:space:]]|=)" \
        "${key} ${value}" \
        "$reason" || { _sshd_rollback; return 1; }

    _sshd_single_main_directive "$key" "$value" "$reason" || {
        _sshd_rollback
        return 1
    }
    _sshd_neutralize_dropins "$key" "$value" "$reason" || {
        _sshd_rollback
        return 1
    }
    _SSHD_DESIRED+=("${key} ${value}")
}

# ------------------------------------------------------------
# Проверяет, есть ли хотя бы один непустой ключ в authorized_keys.
# Это только предупреждение: ключ должен быть проверен реальным входом
# в отдельной SSH-сессии, прежде чем отключать аутентификацию паролем.
# Используем домашние каталоги из базы пользователей, а не только /home/*.
# ------------------------------------------------------------
_sshd_any_keys() {
    local name _ password uid gid gecos home shell file
    while IFS=: read -r name password uid gid gecos home shell; do
        [ -n "$home" ] || continue
        file="$home/.ssh/authorized_keys"
        if [ -f "$file" ] && grep -qvE '^[[:space:]]*(#|$)' "$file"; then
            return 0
        fi
    done < <(getent passwd)
    return 1
}

# ------------------------------------------------------------
# Восстанавливает все SSH-файлы, которые этот запуск успел сохранить.
# Каталог бэкапа содержит полный путь от корня: etc/ssh/.... Новые
# конфиги модуль не создаёт, поэтому удалять при откате нечего.
# ------------------------------------------------------------
_sshd_rollback() {
    local source rel
    [ -d "$BACKUP_DIR/etc/ssh" ] || return 0

    while IFS= read -r -d '' source; do
        rel="${source#"$BACKUP_DIR"/}"
        if ! cp -p "$source" "/$rel"; then
            report "ОШИБКА ОТКАТА: не удалось восстановить /$rel"
            return 1
        fi
        report "ОТКАТ: восстановлен /$rel"
    done < <(find "$BACKUP_DIR/etc/ssh" -type f -print0)
}

# Мягко перечитывает настройки, не обрывая текущие SSH-сессии.
# Разные Debian/Ubuntu версии используют имя службы ssh или sshd.
_sshd_reload_service() {
    systemctl reload ssh 2>/dev/null \
        || systemctl restart ssh 2>/dev/null \
        || systemctl restart sshd 2>/dev/null
}

# После отката синхронизируем и socket unit, и службу sshd с восстановленными файлами.
_sshd_restore_runtime() {
    local port_changed="$1" failed=0
    systemctl daemon-reload || failed=1
    if [ "$port_changed" = 1 ] && systemctl is-active --quiet ssh.socket 2>/dev/null; then
        systemctl restart ssh.socket || failed=1
    fi
    _sshd_reload_service || failed=1
    if [ "$failed" = 0 ]; then
        report "Откат применён к работающей службе SSH"
    else
        report "ОШИБКА: файлы восстановлены, но службу/socket SSH не удалось полностью перечитать"
    fi
    return "$failed"
}

# ------------------------------------------------------------
# Сверяет ожидаемые параметры с итогом sshd -T. Для списков (например,
# AllowUsers) слова сравниваются без учёта регистра и порядка.
# ------------------------------------------------------------
_sshd_verify() {
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"
    local out item key val actual want bad=0

    out="$(sshd -T -f "$F" 2>/dev/null)" || {
        report "ОШИБКА: не удалось выполнить sshd -T"
        return 1
    }

    _sshd_normalize() {
        tr '[:upper:]' '[:lower:]' <<< "$1" | tr -s ' \n' '\n' | sort | xargs
    }

    for item in "${_SSHD_DESIRED[@]}"; do
        key="${item%% *}"
        val="${item#* }"
        actual="$(grep -i "^${key}[[:space:]]" <<< "$out" | cut -d' ' -f2- | tr '\n' ' ')"
        actual="$(_sshd_normalize "$actual")"
        want="$(_sshd_normalize "$val")"
        if [ "$actual" = "$want" ]; then
            report "ПРОВЕРКА OK:   $key = $val"
        else
            report "ПРОВЕРКА FAIL: $key ожидали '$val', sshd использует '$actual'"
            bad=1
        fi
    done

    if [ "$bad" = 1 ]; then
        echo "Расхождения: проверь sshd -T -f '$F' и директивы Match в подключаемых файлах."
        return 1
    fi
    return 0
}

# ------------------------------------------------------------
# Проверяет, перечитывает и проверяет конфигурацию до подтверждения
# успеха. При ошибке синтаксиса, systemd или итоговых значений файлы
# возвращаются из бэкапа этого запуска; попытка вернуть runtime также
# явно отражается в отчёте.
# ------------------------------------------------------------
_sshd_apply() {
    local port_changed="$1"
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"

    # На некоторых системах sshd -t требует существующую runtime-папку.
    if ! mkdir -p /run/sshd; then
        report "ОШИБКА: не удалось подготовить /run/sshd"
        _sshd_rollback
        return 1
    fi

    if ! sshd -t -f "$F"; then
        report "ОШИБКА: синтаксис sshd_config неверен; откатываю файлы"
        _sshd_rollback
        return 1
    fi

    if ! systemctl daemon-reload; then
        report "ОШИБКА: systemctl daemon-reload завершился с ошибкой; откатываю файлы"
        _sshd_rollback
        return 1
    fi

    # При socket activation порт берётся из сгенерированной конфигурации
    # systemd. Сначала перечитываем generator, затем перезапускаем socket.
    if [ "$port_changed" = 1 ] && systemctl is-active --quiet ssh.socket 2>/dev/null; then
        if ! systemctl restart ssh.socket; then
            report "ОШИБКА: не удалось перезапустить ssh.socket; откатываю изменения"
            _sshd_rollback
            _sshd_restore_runtime "$port_changed"
            return 1
        fi
        report "ssh.socket перезапущен с новым портом"
    fi

    if ! _sshd_reload_service; then
        report "ОШИБКА: не удалось перечитать или перезапустить службу SSH; откатываю изменения"
        _sshd_rollback
        _sshd_restore_runtime "$port_changed"
        return 1
    fi

    if ! _sshd_verify; then
        report "ОШИБКА: эффективные настройки отличаются от ожидаемых; откатываю изменения"
        _sshd_rollback
        _sshd_restore_runtime "$port_changed"
        return 1
    fi

    report "sshd проверен (sshd -t, sshd -T) и применён"
}

# ============================================================
# Главное меню пункта 3
# ============================================================
menu_sshd_config() {
    local F="${SSHD_CONF:-/etc/ssh/sshd_config}"
    local port_changed=0 NP AU
    _SSHD_DESIRED=()

    command -v sshd >/dev/null 2>&1 || {
        report "ОШИБКА: sshd не найден (установи openssh-server)"
        return 1
    }
    [ -f "$F" ] || { report "ОШИБКА: нет файла $F"; return 1; }

    report "Система: $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-?}"), $(ssh -V 2>&1)"

    # Запрет root безопасен только если остаётся администраторский вход.
    if [ -z "$(getent group sudo | cut -d: -f4)" ]; then
        echo "ВНИМАНИЕ: группа sudo не содержит дополнительных пользователей."
        echo "Сначала создай пользователя и проверь, что у него работает sudo."
        confirm "Всё равно продолжить?" || {
            report "Отменено: нет пользователя в группе sudo"
            return 0
        }
    fi

    # Базовые ограничения. Методами Kerberos/GSSAPI обычный сервер
    # обычно не пользуется; шифры и KexAlgorithms намеренно не меняются,
    # чтобы не ухудшить совместимость и не заменить безопасные defaults.
    sshd_set PermitRootLogin no \
        "Запрещаем вход root по SSH: администрирование выполняется обычным пользователем через sudo." || return 1
    sshd_set MaxAuthTries 3 \
        "Ограничиваем число попыток аутентификации за соединение; при многих ключах в ssh-agent может понадобиться IdentitiesOnly=yes." || return 1
    sshd_set LoginGraceTime 20 \
        "Ограничиваем время на завершение входа: незавершённые подключения не висят до стандартного тайм-аута." || return 1
    sshd_set PermitEmptyPasswords no \
        "Запрещаем вход по пустому паролю." || return 1
    sshd_set PubkeyAuthentication yes \
        "Явно оставляем включённой аутентификацию по публичному ключу." || return 1

    # Отключение keyboard-interactive может отключить PAM/OTP/MFA-вход.
    # Если сервер использует такую схему, не применяй эту настройку вслепую.
    sshd_set KbdInteractiveAuthentication no \
        "Отключаем keyboard-interactive аутентификацию; проверь, что сервер не использует PAM/OTP/MFA через этот метод." || return 1
    sshd_set KerberosAuthentication no \
        "Отключаем Kerberos-аутентификацию, если она не нужна серверу." || return 1
    sshd_set GSSAPIAuthentication no \
        "Отключаем GSSAPI-аутентификацию, если она не нужна серверу." || return 1
    sshd_set X11Forwarding no \
        "Отключаем проброс графики X11, если он не нужен на сервере." || return 1
    sshd_set PermitUserEnvironment no \
        "Не разрешаем пользователям задавать серверные переменные окружения через ~/.ssh/environment." || return 1
    sshd_set ClientAliveInterval 300 \
        "Раз в 300 секунд проверяем, отвечает ли SSH-клиент; это не таймер бездействия командной сессии." || return 1
    sshd_set ClientAliveCountMax 2 \
        "Закрываем соединение после двух проверок без ответа клиента (примерно десять минут без связи)." || return 1

    # Отключение паролей требует заранее установленного и проверенного
    # ключа. Наличие файла само по себе не доказывает, что вход работает.
    echo
    if ! _sshd_any_keys; then
        echo "ВНИМАНИЕ: в домашних каталогах не найден ключ в authorized_keys."
        echo "Без другого рабочего метода входа можно потерять доступ к серверу."
    fi
    if confirm "Отключить PasswordAuthentication? Ключ добавлен и проверен в отдельной сессии?"; then
        sshd_set PasswordAuthentication no \
            "Отключаем парольный вход: продолжай только после проверки входа ключом в отдельной сессии." || return 1
    else
        report "Пропущено: PasswordAuthentication (по выбору пользователя)"
    fi

    # Эти параметры могут быть нужны для туннелей, VS Code Remote-SSH,
    # agent forwarding и переходов через сервер; меняются только с согласием.
    echo
    if confirm "Запретить TCP/agent forwarding? Это отключит ssh -L/-R/-D, ssh -A и может нарушить VS Code Remote-SSH."; then
        sshd_set AllowTcpForwarding no \
            "Запрещаем TCP-туннели через SSH, если они не нужны этому серверу." || return 1
        sshd_set AllowAgentForwarding no \
            "Запрещаем пересылку ssh-agent, если она не нужна этому серверу." || return 1
    else
        report "Пропущено: AllowTcpForwarding/AllowAgentForwarding (по выбору пользователя)"
    fi

    # AllowUsers - глобальный allowlist. Не включай в него шаблон, если
    # не понимаешь, какие логины/адреса он разрешает; sshd -T проверит
    # наличие настройки, но не гарантирует доступ конкретного пользователя.
    echo
    read -rp "AllowUsers - кому разрешён SSH-вход (логины через пробел, Enter = пропустить): " AU
    if [ -n "$AU" ]; then
        if ! [[ "$AU" =~ ^[A-Za-z0-9_.@*?!\ -]+$ ]]; then
            report "ОШИБКА: в AllowUsers допустимы только логины/шаблоны с буквами, цифрами, пробелом, _, ., @, *, ?, ! и -; пропускаю"
        elif [ -n "${SUDO_USER:-}" ] && [[ " $AU " != *" $SUDO_USER "* ]] \
            && ! confirm "Тебя ($SUDO_USER) нет в списке. Подтверди риск потери SSH-доступа."; then
            report "Пропущено: AllowUsers (текущего пользователя нет в списке)"
        else
            sshd_set AllowUsers "$AU" \
                "Ограничиваем SSH-вход перечисленными пользователями и шаблонами." || return 1
        fi
    fi

    # Новый порт не открывается в firewall автоматически без согласия.
    # При активном UFW смена порта отменяется, если правило не добавлено.
    echo
    read -rp "Новый порт SSH, 1024-65535 (Enter = оставить без изменения): " NP
    if [ -n "$NP" ]; then
        if ! [[ "$NP" =~ ^[0-9]{1,5}$ ]]; then
            report "ОШИБКА: порт должен быть числом от 1024 до 65535; пропускаю"
        else
            NP="$((10#$NP))"
            if [ "$NP" -lt 1024 ] || [ "$NP" -gt 65535 ]; then
                report "ОШИБКА: порт должен быть в диапазоне 1024-65535; пропускаю"
            elif command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
                if confirm "UFW включён. Открыть порт $NP/tcp до смены SSH-порта?"; then
                    if ufw allow "$NP/tcp" comment "UOVIOW ssh" >/dev/null; then
                        report "UFW: открыт порт $NP/tcp; старое правило не удалялось"
                    else
                        report "ОШИБКА: UFW не добавил правило; порт SSH не меняю"
                        NP=""
                    fi
                else
                    report "Порт SSH не меняется: правило UFW не было добавлено"
                    NP=""
                fi
            fi

            if [ -n "$NP" ]; then
                sshd_set Port "$NP" \
                    "Нестандартный порт уменьшает автоматический шум в логах, но сам по себе не является защитой." || return 1
                port_changed=1
            fi
        fi
    fi

    # Выполняем проверку, применение и сверку итоговой конфигурации.
    # Любая ошибка возвращает сохранённые конфиги и не объявляется успехом.
    _sshd_apply "$port_changed" || return 1

    echo
    echo "Текущие SSH-порты (проверь также firewall):"
    if command -v ss >/dev/null 2>&1; then
        ss -tln 2>/dev/null | awk 'NR == 1 || /:([0-9]+)[[:space:]]/'
    else
        echo "Команда ss не найдена; проверь systemctl и конфигурацию вручную."
    fi
    echo
    echo "НЕ закрывай текущую сессию: сначала проверь вход в НОВОМ окне."
    [ "$port_changed" = 1 ] && echo "Для нового порта: ssh -p $NP пользователь@сервер"

    local dropin_dir
    dropin_dir="$(dirname "$F")/sshd_config.d"
    if [ -d "$dropin_dir" ] && compgen -G "$dropin_dir/*.conf" >/dev/null; then
        echo "Drop-in файлы: $dropin_dir (проверь Match-блоки отдельно; они намеренно не изменялись)."
    fi
    return 0
}
