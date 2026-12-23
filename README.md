# Kioku · 記憶

Kioku - приложение для интервальных повторений на Linux. Написано на Rust и Qt Quick. Расписание рассчитывается по FSRS, коллекция хранится локально в SQLite. Интерфейс на английском.

Проект в разработке. Это ранняя бета, возможны ошибки и изменения формата базы. Перед обновлением стоит сделать [резервную копию](docs/DATABASE.md).

## Установка на Arch Linux

Для сборки нужны Rust, Cargo, C++17 и Qt 6.8 или новее. Команды выполняются из корня репозитория.

```sh
sudo pacman -S --needed base-devel rust lld qt6-base qt6-declarative qt6-multimedia-ffmpeg noto-fonts-cjk
(cd packaging && makepkg -si)
kioku
```

Если Rust установлен через rustup, пакет `rust` можно пропустить. Сборка через [PKGBUILD](packaging/PKGBUILD) пока экспериментальная.

Без установки можно запустить демо с временной коллекцией через `cargo run --locked -- --demo` или обычный режим через `cargo run --locked`.

## Скриншоты

| Колоды | Повторение |
| --- | --- |
| ![Главное окно](docs/screenshots/home.png) | ![Карточка с фуриганой](docs/screenshots/review.png) |

[Работа с карточками](docs/JAPANESE.md) · [Расписание](docs/SCHEDULER.md) · [Остальная документация](docs/)
