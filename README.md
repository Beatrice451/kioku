# Kioku · 記憶

Локальное приложение для интервальных повторений на Rust и Qt Quick. Вторая альфа для Linux. Интерфейс на английском. Подходит для пробной колоды и небольших коллекций.

![Главная с демонстрационными данными](docs/screenshots/home.png)

## Запуск на Arch Linux

Понадобятся актуальный Rust с Cargo, C++17, Qt 6.8 или новее с qmake6, Qt Quick Controls, Qt Multimedia, шрифт для японского. В рабочем дереве выполните

```sh
sudo pacman -S --needed base-devel rust lld qt6-base qt6-declarative qt6-multimedia-ffmpeg noto-fonts-cjk
cargo run --locked -- --demo
cargo run --locked
```

При наличии rustup используйте установленный через него stable вместо пакета rust. В режиме --demo изменения исчезают при выходе. Для обычного запуска коллекция создаётся пустой. Локальная установка через `cd packaging && makepkg -si` экспериментальная. При сборке нужен интернет для зависимостей Cargo. Для занятий сеть не нужна.

## Что изменилось в 0.1.0-alpha.2

Перед первым запуском закройте старые окна и остановите старый демон. Приложение автоматически сохраняет снимок базы версии 1 и обновляет её до версии 2. Старое приложение с этой базой работать не будет. Для переноса копируйте всю папку данных вместе с media.

- В New deck выберите Parent. В меню колоды можно изменить родителя. Имена колод пока уникальны во всей коллекции. Стрелка сворачивает ветку. Нажатие на родителя запускает занятие по всем его подколодам.
- В Browse выберите тег genki либо genki/02. Кнопка Review запускает повторение по выбранному тегу, колоде и поисковой строке с учётом дневного лимита.
- В Reading можно ввести こ|も||び для 木漏れ日. Обычное чтение тоже работает. В Audio нажмите Choose для копирования локального файла в коллекцию или Audio library для выбора уже сохранённого.
- В Settings доступны задержка Again и максимальный интервал. Изменения действуют на следующие ответы.

## Первое занятие

1. На Home нажмите New deck, введите Genki и сохраните. При создании первой колоды откроется редактор.
2. Введите 山, やま и Mountain. В Tags добавьте genki/01. По желанию включите обратную карточку перед сохранением.
3. Нажмите Save note, затем Start review. Пробел открывает ответ. Клавиши 1–4 соответствуют Again, Hard, Good и Easy.
4. Ctrl+Z отменяет ответ в сессии. Z включает Zen, E открывает редактор, R повторяет звук после раскрытия ответа, Esc возвращает на Home. Ctrl+B переключает меню, Ctrl+N создаёт заметку.
5. В Browse ищите по слову, переводу, тегам или колоде. Удаление заметки удалит и её карточки с историей. Заранее сохраните копию в Settings.

## Команды

```sh
cargo build --locked
target/debug/kioku deck Japanese
target/debug/kioku decks
# Подставьте свой ID вместо 1
target/debug/kioku import 1 examples.tsv
target/debug/kioku stats
target/debug/kioku backup
target/debug/kioku --daemon
```

CSV и TSV читаются в UTF-8. Нужна строка заголовков с front и meaning. Допустимы reading, extra, tags, pitch, kind. Повторный импорт создаст дубликаты. Файл с расширением .tsv разделяется табуляцией. Остальные файлы читаются как CSV с запятыми.

## Проверка

```sh
cargo test --locked
bash tests/smoke.sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software KIOKU_SCREENSHOT=/tmp/review.png KIOKU_PAGE=review target/debug/kioku --demo
```

Для снимков также доступны home, editor, small, stats, browse, tags, settings. Проверено на Debian 13 с Qt 6.8.2 в режиме offscreen. Звук, нативный Wayland, ввод через IME, Arch и реальные настройки afterglow требуют отдельного прогона.

## Документация

- [План разработки](docs/ROADMAP.md) и [бэклог](docs/BACKLOG.md)
- [Цели](docs/VISION.md) и [требования](docs/REQUIREMENTS.md)
- [Архитектура](docs/ARCHITECTURE.md), [хранение и восстановление](docs/DATABASE.md), [IPC](docs/IPC.md)
- [Дизайн](docs/DESIGN.md), [японский](docs/JAPANESE.md), [планировщик](docs/SCHEDULER.md)

Встроенный шрифт Manrope распространяется по [SIL OFL](fonts/OFL.txt). Условия публикации кода пока не выбраны.
