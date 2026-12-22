# Дизайн

Раскрываемый сайдбар переключается кнопкой меню и Ctrl+B. При ширине меньше 900 px меню сворачивается в панель иконок, при раскрытии перекрывает содержимое. График скрывается, если ширина области контента меньше 735 px. В Zen остаются карточка, оценки и выход из режима.

Главная использует Manrope и Noto Sans CJK JP. Пейзаж отрисован Canvas в Scene.qml. Иконки — векторные пути в Glyph.qml. Резервный фон #121116, поверхность #201f27, акцент #c7b9fc. Синий отмечает новые карточки, розовый — обучение, мятный — повторение.

Экспериментальный адаптер ищет $XDG_STATE_HOME/caelestia/scheme.json либо ~/.local/state/caelestia/scheme.json. Путь можно переопределить через KIOKU_SCHEME. Поддерживаются шестизначные RGB-значения primary, surface, surfaceContainer, surfaceContainerLow, onSurface, onSurfaceVariant на верхнем уровне или внутри colours либо colors. Перечитывание происходит при запросах. Демо всегда использует резервную схему. Формат личного форка и контраст ещё не проверены.

## Снимки работающей альфы

[Главный экран](screenshots/home.png) · [Узкое окно](screenshots/small.png) · [Редактор](screenshots/editor.png) · [Повторение](screenshots/review.png) · [Поиск](screenshots/browse.png) · [Статистика](screenshots/stats.png)
