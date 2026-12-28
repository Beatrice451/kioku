# Kioku · 記憶

Kioku - приложение для интервальных повторений. Написано на Rust и Qt Quick. Расписание рассчитывается по FSRS, коллекция хранится локально в SQLite. По умолчанию интерфейс на английском. В разделе **Settings** выберите **Русский** в правом верхнем углу. Язык меняется сразу.

Проект в разработке. Это ранняя бета, возможны ошибки и изменения формата базы. Перед обновлением стоит сделать [резервную копию](docs/DATABASE.md).

## Установка на Arch Linux

Для сборки нужны Rust, Cargo, C++17 и Qt 6.8 или новее. Команды выполняются из корня репозитория.

```sh
sudo pacman -S --needed base-devel rust lld qt6-base qt6-declarative qt6-multimedia-ffmpeg noto-fonts-cjk python curl
(cd packaging && makepkg -si)
kioku
```

Пакет называется `kioku-srs`, команда запуска - `kioku`. Если раньше вы установили нашу сборку как `kioku`, при установке нового пакета подтвердите удаление старого в pacman. Коллекция и настройки сохранятся. Одноимённый пакет [kioku в AUR](https://aur.archlinux.org/packages/kioku) принадлежит другому проекту.

Если Rust установлен через rustup, пакет `rust` можно пропустить. Сборка через [PKGBUILD](packaging/PKGBUILD) пока экспериментальная.

Без установки можно запустить демо с временной коллекцией через `cargo run --locked -- --demo` или обычный режим через `cargo run --locked`.

Словари, примеры и записи можно скачать в **Settings → Offline resources → Manage**.

## Windows x64

[Ручная сборка и перенос коллекции](docs/WINDOWS.md). Поддержка Windows экспериментальная.

## Скриншоты

| Колоды | Повторение |
| --- | --- |
| ![Главное окно](docs/screenshots/home.png) | ![Карточка с фуриганой](docs/screenshots/review.png) |

[Шаблоны и маски](docs/STUDY.md) · [Японский язык](docs/JAPANESE.md) · [Расписание](docs/SCHEDULER.md) · [Остальная документация](docs/)
