# №36. Подготовить два аккаунта и список для ручной проверки

Бэкенд, AGENTS.md §6 и contract.md §2.1, §2.4. В app/local.py добавить явную команду и локальную фабрику приложения, в compose.local.yaml ограничить запуск локальным Compose. В schemas/auth, services/auth и repositories/auth выделить UserPublic и выборку остальных пользователей. Публичный API и миграции не меняются.

При конфликте идентификаторов или пароля откатить обе операции. Проверить вход, сохранение ID, защиту списка, отсутствие email и текущего пользователя в tests/integration и проверку ограничений в tests/unit.

## Запуск из Backend

```sh
docker compose --env-file .env.docker -f compose.yaml -f compose.local.yaml up -d --build --wait
read -rs BOT_PASSWORD
export BOT_PASSWORD
docker compose --env-file .env.docker -f compose.yaml -f compose.local.yaml exec -T -e BOT_PASSWORD api python -m app.local
unset BOT_PASSWORD
```

Пароль ввести по AGENTS.md. С №41 временный список удалён. Дополнение Compose разрешает только запуск команды подготовки. Чтобы отключить её, запустить обычный состав командой `docker compose --env-file .env.docker up -d --wait`. Аккаунты сохраняются.
