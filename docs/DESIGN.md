# Интерфейс и темы

`Ctrl+B` переключает боковую панель. При ширине окна меньше 900 пикселей она открывается поверх содержимого. В режиме Zen (`Z`) панель скрыта.

Шаблоны карточек описаны в [templates.json](../src/templates.json). [Blocks.js](../qml/Blocks.js) выбирает блоки, [Ruby.qml](../qml/Ruby.qml) отображает фуригану.

## Caelestia

Kioku следит за `$XDG_STATE_HOME/caelestia/scheme.json` (обычно `~/.local/state/caelestia/scheme.json`). Другой путь можно задать через `KIOKU_SCHEME`. Команда `kioku palette` выводит принятые цвета.

Режим задаёт поле `mode`. Если его нет, Kioku сравнивает яркость `surface` и `onSurface`. [Проверка палитры](../src/theme.rs) учитывает контраст текста и фона. При ошибке чтения остаются предыдущие цвета. Переход занимает 300 мс.

Обычное демо использует встроенные цвета. Для запуска с системной палитрой выполните `bash scripts/check-environment.sh --demo` после сборки.

[Светлая тема](screenshots/light.jpg) · [Узкое окно](screenshots/small.png) · [Настройки клавиш](screenshots/keys.png)
