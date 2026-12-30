# Проверка сборки

Для Windows см. [сборку и проверку Windows x64](WINDOWS.md). Ниже приведены команды для Linux.

Установите [зависимости](../README.md) и Python 3. Выполняйте команды из корня репозитория.

```sh
cargo fmt --check
cargo build --locked
cargo test --locked
bash tests/smoke.sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests
```

Сценарий [smoke.sh](../tests/smoke.sh) использует временные каталоги XDG. Нужны локальные Unix-сокеты и модуль Qt offscreen.

## Проверка интерфейса

Проверки в `tests/smoke.sh` охватывают создание масок, обрезку изображения, пропуски и ввод ответа. Вручную проверьте вставку из буфера обмена, перетаскивание и масштабирование схемы по [инструкции](STUDY.md).

Команда `bash scripts/check-environment.sh --demo` выводит сведения о Qt, Wayland, шрифтах и палитре, затем запускает демо. Для проверки со встроенными цветами используйте `MEGURI_SCHEME="" target/debug/meguri-srs --demo`.

Проверьте узкое окно и режим Zen. Введите 今日の天気 через IME, добавьте [чтение и аудио](JAPANESE.md). Сохраните заметку, найдите её через `Ctrl+F` и начните занятие. Проверьте звук, отмену оценки и смену темы.

### Снимки экранов

```sh
shots=$(mktemp -d)
for page in home small review editor; do
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    MEGURI_PAGE="$page" MEGURI_SCREENSHOT="$shots/$page.png" target/debug/meguri-srs --demo
done
printf '%s\n' "$shots"
```

Для снимков русской версии демо задайте `MEGURI_LANGUAGE=ru`. Проверьте смену языка в настройках и сохранение названий колод и полей. Демо хранит настройки только до выхода.

Для проверки масштаба задайте `QT_SCALE_FACTOR=1.5`. При съёмке через Qt offscreen переменная `MEGURI_SIZE=520x520` меняет размер уже открытого окна перед снимком.

Команда `bash tests/responsive.sh "$shots"` сохраняет снимки при разных размерах окна и масштабе 100% и 150%. Скрипт проверяет размер PNG и сообщения QML. Вручную проверьте отступы, видимость кнопок, длинные названия и прокрутку ответа.

## Проверка сохранения данных

Для нескольких запусков с одной тестовой коллекцией используйте временный профиль. Команды в скобках ограничивают область действия переменных окружения.

```sh
profile=$(mktemp -d)
printf '%s\n' "$profile"
(
    export MEGURI_NO_DAEMON=1 XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config"
    target/debug/meguri-srs deck Genki
    target/debug/meguri-srs import 1 examples.tsv
    target/debug/meguri-srs
    target/debug/meguri-srs
)
```

При первом запуске добавьте заметку со звуком и оцените карточку. Закройте окно. При втором запуске проверьте историю и расписание. Для проверки переноса восстановите [архив](DATABASE.md) в другом пустом профиле.

## Выпуск

Для проверки часовых поясов запустите `TZ=America/New_York cargo test --locked study::tests` и повторите с `UTC` и `Asia/Kathmandu`. Тест сравнивает лимиты до и после местной полуночи в дни перехода на летнее и зимнее время.

**Test Windows x64** проверяет перенос Linux → Windows → Linux, запуск ZIP, установку и удаление на временной машине GitHub. Для обычной проверки используйте этот workflow.

**Release Meguri** запускается вручную из `main` и публикует релиз после проверок Windows и пакета в контейнере Arch. Перед запуском сверьте версию в Cargo.toml, Cargo.lock, PKGBUILD и окне настроек. При выпуске новой версии сбрасывайте `pkgrel` до 1. В имени файла пакета на GitHub опускается префикс `1:`, в метаданных pacman он сохраняется.
