# Выпуски Windows: игра и лаунчер

## Статус и каналы

**Текущий checkpoint исходников не равен готовому игровому релизу.** Владелец
ждёт готовый оригинальный Берсерк, атакующие позы и переработанный интерфейс.
Технический тест обновлений допустим только после проверки сборки, ядра игры и
реального Windows launcher. До фактической публичной проверки нельзя сообщать,
что канал уже работает.

Исполняемые файлы никогда не коммитятся в репозиторий. GitHub Releases хранит
два самостоятельных Windows x64 EXE с встроенным Godot PCK, без ZIP/PCK/DLL
как форматов обновления:

- `Rubezh.exe` — игра, версия независимо от версии лаунчера.
- `RubezhLauncher.exe` — установщик/launcher, обновляется независимо от игры.
  Имя фиксировано для безопасной самообновляемой замены файла.
- `update.json` — manifest schema 1. В нём реальные размеры, SHA-256 и прямые
  ссылки на версионированный выпуск, а не изменяемые URL `latest` для EXE.

Стабильный launcher: [latest/download/update.json](https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/latest/download/update.json).
Публичный технический beta launcher:
[beta-channel/update.json](https://raw.githubusercontent.com/mirsh1b/offline-mmorpg-text-vk/refs/heads/beta-channel/update.json).

Beta — отдельный **GitHub prerelease**, который не объявляется Latest и не
меняет stable manifest. Ветка `beta-channel` хранит только изменяемый
указатель `update.json` на неизменяемые версионированные assets. URL
бета-канала жёстко задан в beta launcher; никакой произвольной ссылки,
архива, команды или сервера из манифеста. В stable launcher адрес беты
не используется. Установка и сохранения беты отдельны; production игра
использует `user://rubezh_v4.save`, beta — `user://rubezh_beta_v4.save`.
Ни workflow, ни обновление EXE не копируют и не перезаписывают эти файлы.

## Подготовка выпуска

1. Интегратор обновляет **отдельные версии** в
   [release/channels.json](../release/channels.json). Они должны точно
   совпадать с `[application]` в соответствующих Godot проектах:
   stable — `config/version`; beta game — `config/version.rubezh_qa`;
   beta launcher — `config/version.rubezh_launcher_beta`.
   Подтверждён опубликованный beta.1: game `0.2.0-beta.1`,
   launcher `1.0.0-beta.1`, точный исходный commit `8b5f7210a2a7921c356a6929792bfaa3fcbeec33`. Следующий кандидат меняет только game `0.2.0-beta.2`; launcher остаётся неизменным. Не используйте тот же номер для другого EXE.
   Стабильные версии имеют форму `X.Y.Z`, beta — `X.Y.Z-beta.N`.
   Номер одного компонента может оставаться прежним, если обновляется другой.
2. Обновить честные русские записи changelog (title, body, дата ISO YYYY-MM-DD).
   Пока графика не принята, записывать именно техническую бета-проверку, а
   не объявление готовой игры. Для stable переключить `enabled` только после
   принятия 28 оригинальных idle PNG + 7 атакующих PNG Берсерка, соответствующих
   масок оружия для свечения от фактического улучшения, фактического
   просмотра игры и готового UI.
3. Проверить реальные Windows EXE, установку/обновление обеих программ,
   отдельные данные beta и стабильной игры, выход из приложения и его
   повторный запуск. Зафиксировать точный проверенный commit SHA в основной
   ветке. Версия и оценка визуального качества не заменяют эти проверки.
4. В GitHub Actions выполнить **Reviewed Windows release** на `main`:
   выбрать канал, указать полный проверенный SHA, поставить
   `windows_reviewed` только после реальной Windows проверки, а `publish`
   только после разрешения выпуска. `publish=false` создаёт только
   проверенный artifact для QA; ничего публичного не публикуется.
5. Если доступен лишь native branch-create trigger, после естественной проверки
   maintainer может создать отдельную ветку с именем
   `release-request/beta-<40-символьный SHA>` **указывающую непосредственно
   на этот точный текущий main SHA**. Нативное событие GitHub Actions `create` срабатывает на создание Git ref через обычный Git или API; дальнейшие push в существующую ветку не являются запросом. Создание такой ветки является явным
   запросом на технический prerelease, а не способом обойти недостающие
   права. Ни обычные коммиты в main, ни рабочие ветки, ни теги автоматически
   не публикуют игру. Stable допускается только ручным workflow.

Workflow дважды проверяет точный SHA текущего удалённого main: до сборки
и перед публикацией. Сборка использует официальные Godot 4.8
`Godot_v4.8-stable_linux.x86_64.zip` и export templates из
[GodotBuilder 4.8-stable](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable),
с фиксированными SHA-256 ZIP/TPZ и Windows шаблона, затем проверяет строку
версии двигателя. GitHub Actions checkout/upload/download закреплены
конкретными commit SHA. Runner собирает только нужные Godot проекты во
временных рабочих папках, запускает core regression 26, проверки
Берсерка/экономики/внешности, миграцию настоящего старого v4-save,
UI smoke всех вкладок в 1920×1080 и 2560×1440, точные маски существующих
обликов и launcher updater QA. Stable дополнительно запрещён при
отсутствии обязательного искусства и строгого art gate. В технической
бете этот графический статус честно обозначен, не скрыт.

Сборка использует только `contents: read`, отключает persist-credentials
и исключает GitHub токен из runtime тестов. Только отдельная publish job
получает `contents: write`. Она повторно проверяет bundle, исходный SHA и
предыдущий manifest. Создаёт **draft** с уникальным тегом, проверяет
полученные GitHub размеры и SHA-256, публикует и скачивает реальные
публичные EXE повторно с проверкой SHA/размера/PE x64/встроенного PCK.
Указатель `beta-channel` обновляется последним с проверкой предыдущей версии
файла, без force push. Затем повторно проверяется точный публичный URL.
Версия launcher не растёт вместе с игрой: неизменяемый EXE скачивается
из предыдущего публичного выпуска, проверяется и его прежняя
версионированная ссылка, SHA и размер сохраняются в новом манифесте.
В новой карточке Releases повторно присутствует байт-в-байт тот же EXE
для удобного ручного скачивания.

Теги вида `beta-v0.2.0-beta.1-launcher-v1.0.0-beta.1` или
`release-v0.2.0-launcher-v1.0.0` никогда не переиспользуются. Ни `--clobber`,
ни редактирование старых assets, ни force push тегов не допускаются.
Если публикация прервана, сохранённый draft не считается выпуском.
Сначала выяснить его состояние и сравнить исходный SHA и assets;
другой номер версии для исправленных байтов предпочтительнее
переписывания старого тега. Не удалять старые версионированные assets:
они могут оставаться актуальным URL неизменённого компонента.

## Локальная техническая QA

Из корня исходников:

```sh
python3 -B -m unittest discover -s release -p 'test_*.py' -v
python3 -B release/release_tool.py verify-exe /absolute/path/Rubezh.exe
python3 -B release/release_tool.py verify-exe /absolute/path/RubezhLauncher.exe
```

Unit tests моделируют первый релиз, game-only update и launcher-only update,
отклоняют downgrade, тот же номер с другими байтами, неверный SHA/размер,
невалидные URL/JSON/EXE, смешение каналов, неверный main SHA и повреждённый
bundle. Тестовые синтетические PE/PCK — только граничные фикстуры, не
пригодные для игры. Реальные экспортированные Godot EXE проверяются отдельно.

Полная локальная подготовка (чистая рабочая ветка и уже установленный
проверенный Godot 4.8 + Windows export template):

```sh
XDG_DATA_HOME=/absolute/path/to/isolated/export-template-data   python3 -B release/prepare_release.py   --root "$PWD" --channel beta --commit "$(git rev-parse HEAD)"   --scratch /absolute/new/build-dir --output /absolute/new/bundle-dir   --godot /absolute/path/to/godot
```

Обязательный game QA также проверяет настоящую заточку и решения NPC
по редкому луту, рейтинговую 2v2/5v5 и её сохранение, причинные карьерные
и гильдейские транзакции, точные body anchors, маски и свечение оружия.
Dense UI smoke уже проверяет 1920×1080 и 2560×1440; отсутствие обязательного
скрипта блокирует выпуск. Проверка существующих body anchors не выдаёт
отсутствующий арт за готовый: полный strict production art gate остаётся
обязательным для stable.

Локальная подготовка не публикует ничего. Публикация инструмента требует
контекста проверенного GitHub Actions job и его разрешений. Проверять
реальную доступность после выпуска по точному публичному manifest URL и
оба публичных standalone EXE по их SHA и размеру. Если GitHub запрещает
создавать workflow, запускать Actions или записывать Releases, остановиться
и сообщить о недостающем праве; не обходить это ограничение. На исходном
checkpoint публичный `latest/download/update.json` отсутствовал (HTTP 404),
а список Actions workflows был пуст. Это не подтверждённый канал обновлений.


## Gate пользовательской беты

Прежняя техническая идея неполного visual beta заменена владельцем на пользовательский кандидат только после готовых фактических изображений и production canonical timing. `prepare_release.py` теперь требует `ACTIVITY_TIMING_READY := true`, strict 35 idle +14 attack PNG/масок и реальные Godot asset tests для обоих каналов, не только stable. Сохраняет исторические 26 core tests с точным `--legacy-immediate-qa` только в source/editor headless (никакого обхода в экспортированной игре) и отдельно actual default canonical mode/worker/physiology/offline/receipt/UI suites, полный natural 24h + aged offline parity, настоящие старые 3/4-class save fixtures. Версия beta остаётся 0.2.0-beta.1 / launcher1.0.0-beta.1 до первой фактической публичной публикации. Реальная native QA и проверка публичного endpoint необходимы перед заявлением auto-update; прежний 404 не считается работающим каналом.
