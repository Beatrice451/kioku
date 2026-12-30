# Командная строка и фоновая служба

При запуске из исходников вместо `meguri-srs` используйте `target/debug/meguri-srs`.

| Команда | Действие |
| --- | --- |
| `meguri-srs --demo` | Временная коллекция |
| `meguri-srs deck Japanese` | Создание колоды |
| `meguri-srs decks` | Список колод с идентификаторами |
| `meguri-srs import 1 examples.tsv` | Импорт в колоду с ID 1 |
| `meguri-srs stats` | Статистика |
| `meguri-srs audit` | Проверка путей к аудиофайлам |
| `meguri-srs backup` | [Резервная копия](DATABASE.md) |

Повторный импорт из терминала создаёт дубликаты. Для предварительного просмотра используйте **Settings → Import**.

## Служба

Если вы включали службу Kioku, перед заменой пакета выполните `systemctl --user disable --now kioku.service`. После установки выполните `systemctl --user daemon-reload` и при необходимости `systemctl --user enable --now meguri-srs.service`.

Служба необязательна. Запуск - `meguri-srs --daemon` или `systemctl --user start meguri-srs.service` после установки пакета. Клиенты подключаются автоматически. Пути к базе и настройкам берутся из окружения службы.

Сокет `$XDG_RUNTIME_DIR/meguri-srs.sock` принимает один JSON-запрос до 1 МиБ на соединение. Пример запроса сводки:

```sh
printf '%s\n' '{"op":"list","view":"summary"}' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/meguri-srs.sock"
```

Запрос `list` без `view` может вернуть все заметки. Каталог сокета должен быть доступен только владельцу. Для [тестового профиля](TESTING.md) задайте `MEGURI_NO_DAEMON=1`.
