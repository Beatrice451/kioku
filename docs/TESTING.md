# Проверка сборки

Установите [зависимости](../README.md) и Python 3. Выполняйте команды из корня репозитория.

```sh
cargo fmt --check
cargo build --locked
cargo test --locked
bash tests/smoke.sh
```

Сценарий [smoke.sh](../tests/smoke.sh) использует временные каталоги XDG. Нужны локальные Unix-сокеты и модуль Qt offscreen.

## Проверка интерфейса

Команда `bash scripts/check-environment.sh --demo` выводит сведения о Qt, Wayland, шрифтах и палитре, затем запускает демо. Для проверки со встроенными цветами используйте `target/debug/kioku --demo`.

Проверьте узкое окно и режим Zen. Введите 今日の天気 через IME, добавьте [чтение и аудио](JAPANESE.md). Сохраните заметку, найдите её через `Ctrl+F` и начните занятие. Проверьте звук, отмену оценки и смену темы.

### Снимки экранов

```sh
shots=$(mktemp -d)
for page in home small review editor; do
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    KIOKU_PAGE="$page" KIOKU_SCREENSHOT="$shots/$page.png" target/debug/kioku --demo
done
printf '%s\n' "$shots"
```

Для проверки масштаба задайте `QT_SCALE_FACTOR=1.5`.

## Проверка сохранения данных

Для нескольких запусков с одной тестовой коллекцией используйте временный профиль. Команды в скобках ограничивают область действия переменных окружения.

```sh
profile=$(mktemp -d)
printf '%s\n' "$profile"
(
    export KIOKU_NO_DAEMON=1 XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config"
    target/debug/kioku deck Genki
    target/debug/kioku import 1 examples.tsv
    target/debug/kioku
    target/debug/kioku
)
```

При первом запуске добавьте заметку со звуком и оцените карточку. Закройте окно. При втором запуске проверьте историю и расписание. Для проверки переноса восстановите [архив](DATABASE.md) в другом пустом профиле.
