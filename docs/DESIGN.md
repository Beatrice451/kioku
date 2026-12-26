# Интерфейс и темы

`Ctrl+B` переключает боковую панель. При ширине окна меньше 900 пикселей она открывается поверх содержимого. В режиме Zen (`Z`) панель скрыта.

Поля, макеты сторон и настройки колод хранятся в SQLite. Базовые макеты описаны в [templates.json](../src/templates.json). [Blocks.js](../qml/Blocks.js) выбирает блоки и группирует их в строки. Предпросмотр и занятие используют один компонент CardFace в [Main.qml](../qml/Main.qml). [Ruby.qml](../qml/Ruby.qml) отображает фуригану.

## Caelestia

Kioku следит за `$XDG_STATE_HOME/caelestia/scheme.json` (обычно `~/.local/state/caelestia/scheme.json`). Другой путь можно задать через `KIOKU_SCHEME`. Команда `kioku palette` выводит принятые цвета.

Режим задаёт поле `mode`. Если его нет, Kioku сравнивает яркость `surface` и `onSurface`. [Проверка палитры](../src/theme.rs) учитывает контраст текста и фона. При ошибке чтения остаются предыдущие цвета. Переход занимает 300 мс.

Демо использует ту же палитру, что и обычный режим. Для встроенных цветов запустите `KIOKU_SCHEME="" cargo run --locked -- --demo`.

[Светлая тема](screenshots/light.jpg) · [Узкое окно](screenshots/small.png) · [Настройки клавиш](screenshots/keys.png)
