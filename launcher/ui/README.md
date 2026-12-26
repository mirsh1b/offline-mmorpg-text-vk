# Интерфейс лаунчера «Рубеж»

Независимый проект Godot 4.8: стабильный лаунчер 1.0.0 и явно помеченный отдельный бета-канал 1.0.0-beta.1. Версия определяется через feature override `application/config/version`, одинаково для UI и апдейтера. В лаунчер входят копии оригинальных ресурсов игры `assets/art/generated/background_volcano_painted.png` и `hero_warrior.png` (в проекте лаунчера: `assets/art/volcano.png` и `guardian.png`), оригинальный векторный знак `crest.svg` и Noto Sans/Noto Serif с поставляемой лицензией OFL. Внешние платные ассеты и платежные данные не используются.

Интерфейс создаёт `res://updater/launcher_updater.gd` только после проверки статического helper-режима, подписывается на его полные снимки состояния и вызовет `initialize()` ровно один раз. Флаги `can_*` определяют доступность всех действий. Кнопка запуска дополнительно требует подтверждённую локальную установку `game_installed`. Установка, хеширование, скачивание, замена файлов и запуски принадлежат апдейтеру, а не интерфейсу. Если модуль отсутствует, кнопки остаются закрыты.

## Проверка

Из директории проекта лаунчера (тестовый XDG/AppData отдельно):

```
godot --headless --editor --import --quit
godot --headless --script res://ui/qa/launcher_smoke.gd -- --size=1920x1080
```

Первый тест smoke проверяет реальный экран; затем, без изменения файлов игры, использует явно тестовые снимки и ActionProbe, чтобы проверить форматирование прогресса, видимость ошибок и вызовы кнопок. Они не входят в производственный экспорт.

Нативные Windows x64 профили:

```
godot --headless --export-release "Windows Desktop" /path/stable/RubezhLauncher.exe
godot --headless --export-release "Windows Visual QA" /path/stable-qa/RubezhLauncher.exe
godot --headless --export-release "Windows Beta" /path/beta/RubezhLauncher.exe
godot --headless --export-release "Windows Beta Visual QA" /path/beta-qa/RubezhLauncher.exe
```

Запуск одного из QA-файлов в собственной отдельной временной папке; имя exe всегда `RubezhLauncher.exe`, необходимое для проверенного обновления лаунчера:

```
RubezhLauncher.exe -- --launcher-capture --size=1920x1080
```

Этот QA-режим ждёт фактического состояния исходной проверки обновлений (до 8 секунд), сохраняет реальный PNG кадра и JSON с наблюдаемыми статусами рядом с QA exe и завершается. Никаких искусственных новостей, установленных версий или загруженных байтов не добавляется. В основном профиле код захвата не экспортируется.

Бета-профили имеют только свой feature `rubezh_launcher_beta`: отдельный канал апдейтера и его папку установки. Пользователю явно сообщается, что это тестовый канал с возможными ошибками и визуальными доработками.

Проверка layout экспортированного QA PCK в Godot runtime: `godot --headless --main-pack /path/launcher-beta-qa.pck -- --launcher-layout-check --size=1920x1080`. Этот флаг не сохраняет изображения и не подменяет состояние апдейтера.
