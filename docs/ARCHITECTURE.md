# Архитектура

Meguri собирается как один пакет Rust. [build.rs](../build.rs) запускает CXX-Qt Builder. [ui.qrc](../ui.qrc) включает в сборку QML, JavaScript и шрифт Manrope.

- [main.rs](../src/main.rs) выбирает режим запуска и открывает коллекцию.
- [app.cpp](../src/app.cpp) создаёт приложение Qt и передаёт объект `Backend` в [Main.qml](../qml/Main.qml).
- [bridge.rs](../src/bridge.rs) передаёт JSON между QML и Rust. Метод `request` синхронный. Метод `submit` выполняет запрос в рабочем потоке и возвращает результат через `CxxQtThread`.
- [platform.rs](../src/platform.rs) выбирает каталоги и запускает Python и curl. В Windows ядро работает внутри процесса.
- В Linux [ipc.rs](../src/ipc.rs) направляет запрос в локальное ядро или [фоновую службу](IPC.md).
- [query.rs](../src/query.rs) возвращает сводку (`summary`), страницу до 40 заметок (`browse`) или одну карточку (`review`).
- [core.rs](../src/core.rs) рассчитывает интервалы и записывает ответы. [study.rs](../src/study.rs) применяет [лимиты](SCHEDULER.md).

Перед сохранением редактор сверяет исходную версию заметки с базой. Поле `revision` защищает карточку от повторной записи устаревшей оценки.
