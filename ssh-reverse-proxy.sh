#!/bin/bash

# Interactive SSH Reverse Proxy Manager for Remnawave nodes
# Creates, checks, and removes reverse SSH tunnels from a node to the panel

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

CONFIG_FILE="$HOME/.ssh-reverse-proxy.conf"
PID_FILE="/tmp/ssh-reverse-proxy.pid"
LOG_FILE="/tmp/ssh-reverse-proxy.log"

# Defaults
PANEL_HOST=""
PANEL_USER="root"
PANEL_PORT="22"
LOCAL_PORT="2222"
REMOTE_PORT="2222"
KEY_PATH="$HOME/.ssh/panel_tunnel"

load_config() {
    if [[ -f "$CONFIG_FILE" ]]; then
        source "$CONFIG_FILE"
    fi
}

save_config() {
    cat > "$CONFIG_FILE" << EOF
PANEL_HOST="$PANEL_HOST"
PANEL_USER="$PANEL_USER"
PANEL_PORT="$PANEL_PORT"
LOCAL_PORT="$LOCAL_PORT"
REMOTE_PORT="$REMOTE_PORT"
KEY_PATH="$KEY_PATH"
EOF
    echo -e "${GREEN}Конфиг сохранён: $CONFIG_FILE${NC}"
}

check_key() {
    if [[ ! -f "$KEY_PATH" ]]; then
        echo -e "${YELLOW}Генерация SSH-ключа...${NC}"
        ssh-keygen -t ed25519 -f "$KEY_PATH" -N "" -q
        echo -e "${GREEN}Ключ создан: $KEY_PATH${NC}"
        echo -e "${CYAN}Публичный ключ:${NC}"
        cat "${KEY_PATH}.pub"
        echo
    fi
}

add_key_to_panel() {
    load_config
    if [[ -z "$PANEL_HOST" ]]; then
        echo -e "${RED}Сначала настрой параметры (хост панели)!${NC}"
        sleep 1
        return
    fi
    check_key
    echo -e "${YELLOW}Добавление публичного ключа на панель...${NC}"
    echo -e "${CYAN}Введи пароль от панели, если спросит:${NC}"
    if command -v ssh-copy-id >/dev/null 2>&1; then
        ssh-copy-id -i "${KEY_PATH}.pub" -p "$PANEL_PORT" "${PANEL_USER}@${PANEL_HOST}"
    else
        # Fallback without ssh-copy-id
        cat "${KEY_PATH}.pub" | ssh -p "$PANEL_PORT" "${PANEL_USER}@${PANEL_HOST}" \
            "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
    fi
    if [[ $? -eq 0 ]]; then
        echo -e "${GREEN}Ключ успешно добавлен на панель.${NC}"
    else
        echo -e "${RED}Не удалось добавить ключ. Проверь доступ и пароль.${NC}"
    fi
}

menu_main() {
    clear
    echo -e "${CYAN}=== SSH Reverse Proxy Manager ===${NC}"
    echo "1. Настроить параметры"
    echo "2. Добавить публичный ключ на панель"
    echo "3. Создать / запустить туннель"
    echo "4. Проверить статус"
    echo "5. Остановить / удалить туннель"
    echo "6. Показать публичный ключ"
    echo "0. Выход"
    echo
    read -rp "Выбери пункт: " choice
    case $choice in
        1) menu_config ;;
        2) add_key_to_panel; read -rp "Нажми Enter..."; menu_main ;;
        3) create_tunnel ;;
        4) check_status ;;
        5) remove_tunnel ;;
        6) show_key ;;
        0) exit 0 ;;
        *) echo -e "${RED}Неверный выбор${NC}"; sleep 1; menu_main ;;
    esac
}

menu_config() {
    clear
    echo -e "${CYAN}=== Настройка ===${NC}"
    read -rp "IP/хост панели [$PANEL_HOST]: " input
    PANEL_HOST="${input:-$PANEL_HOST}"
    read -rp "Пользователь панели [$PANEL_USER]: " input
    PANEL_USER="${input:-$PANEL_USER}"
    read -rp "SSH-порт панели [$PANEL_PORT]: " input
    PANEL_PORT="${input:-$PANEL_PORT}"
    read -rp "Локальный порт ноды [$LOCAL_PORT]: " input
    LOCAL_PORT="${input:-$LOCAL_PORT}"
    read -rp "Удалённый порт на панели [$REMOTE_PORT]: " input
    REMOTE_PORT="${input:-$REMOTE_PORT}"
    save_config
    echo -e "${GREEN}Готово.${NC}"
    sleep 1
    menu_main
}

create_tunnel() {
    load_config
    if [[ -z "$PANEL_HOST" ]]; then
        echo -e "${RED}Сначала настрой параметры!${NC}"
        sleep 1
        menu_main
        return
    fi
    check_key
    echo -e "${YELLOW}Запуск туннеля...${NC}"
    # Kill existing
    if [[ -f "$PID_FILE" ]]; then
        kill "$(cat "$PID_FILE")" 2>/dev/null || true
        rm -f "$PID_FILE"
    fi
    nohup ssh -i "$KEY_PATH" \
        -o StrictHostKeyChecking=accept-new \
        -o ServerAliveInterval=30 \
        -o ServerAliveCountMax=3 \
        -o ExitOnForwardFailure=yes \
        -f -N \
        -R "0.0.0.0:${REMOTE_PORT}:localhost:${LOCAL_PORT}" \
        "${PANEL_USER}@${PANEL_HOST}" -p "$PANEL_PORT" \
        > "$LOG_FILE" 2>&1 &
    echo $! > "$PID_FILE"
    sleep 2
    if ss -tlnp 2>/dev/null | grep -q ":${REMOTE_PORT} " || netstat -tlnp 2>/dev/null | grep -q ":${REMOTE_PORT} "; then
        echo -e "${GREEN}Туннель запущен. PID: $(cat "$PID_FILE")${NC}"
    else
        echo -e "${RED}Не удалось запустить. Смотри лог: $LOG_FILE${NC}"
        cat "$LOG_FILE" 2>/dev/null || true
    fi
    read -rp "Нажми Enter..."
    menu_main
}

check_status() {
    clear
    echo -e "${CYAN}=== Статус туннеля ===${NC}"
    if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        echo -e "${GREEN}Процесс работает. PID: $(cat "$PID_FILE")${NC}"
    else
        echo -e "${RED}Процесс не найден.${NC}"
    fi
    echo
    echo "Прослушивание на панели (проверь вручную или через ss):"
    echo "  ss -tlnp | grep :${REMOTE_PORT}"
    echo
    if [[ -f "$LOG_FILE" ]]; then
        echo -e "${YELLOW}Последние строки лога:${NC}"
        tail -10 "$LOG_FILE"
    fi
    read -rp "Нажми Enter..."
    menu_main
}

remove_tunnel() {
    echo -e "${YELLOW}Остановка туннеля...${NC}"
    if [[ -f "$PID_FILE" ]]; then
        kill "$(cat "$PID_FILE")" 2>/dev/null || true
        rm -f "$PID_FILE"
        echo -e "${GREEN}Процесс остановлен.${NC}"
    else
        echo -e "${YELLOW}PID-файл не найден. Пробую убить по имени...${NC}"
        pkill -f "ssh.*${PANEL_HOST}.*${REMOTE_PORT}" || true
    fi
    echo -e "${GREEN}Готово.${NC}"
    sleep 1
    menu_main
}

show_key() {
    check_key
    echo -e "${CYAN}Публичный ключ:${NC}"
    cat "${KEY_PATH}.pub"
    echo
    read -rp "Нажми Enter..."
    menu_main
}

# Main
load_config
menu_main
