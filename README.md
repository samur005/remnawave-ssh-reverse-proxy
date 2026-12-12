# SSH Reverse Proxy Manager

Интерактивный скрипт для создания, проверки и удаления SSH reverse proxy между нодой Remnawave и панелью.

## Использование

На сервере **ноды**:

```bash
curl -sL https://raw.githubusercontent.com/samur005/remnawave-ssh-reverse-proxy/main/ssh-reverse-proxy.sh -o ssh-reverse-proxy.sh
chmod +x ssh-reverse-proxy.sh
./ssh-reverse-proxy.sh
```

Меню:

1. Настроить параметры (хост панели, порты и т.д.)
2. Создать / запустить туннель
3. Проверить статус
4. Остановить / удалить туннель
5. Показать публичный ключ (для добавления на панель)

## Примечания

- На панели должен быть включён `GatewayPorts yes` в sshd_config.
- Публичный ключ скрипта нужно добавить в `~/.ssh/authorized_keys` на панели.
- После запуска туннеля в панели Remnawave укажи адрес ноды как IP панели и порт туннеля.
