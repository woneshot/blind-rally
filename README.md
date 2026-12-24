# Blind Rally

**English** | [Русский](#русский)

## English

*Blind Rally* is a cooperative rally simulator built with **Godot 4.7.2**, where the driver and navigator operate as one crew. It includes local split-screen and network play over localhost/ENet, a 3D cockpit, distinct crew roles, a physical roadbook, vehicle physics, damage, crash recovery, finish flow and replay support. The game interface and coursework report are in Russian.

> The project was originally developed locally in the `ChatGPT/rally` folder and migrated to this public GitHub repository on 24 December 2026. The original folder had no existing Git history, so the current project snapshot was published as a new Git history.

### Features

- cooperative crew gameplay with separate driver and navigator roles;
- local split-screen and network modes;
- 3D cockpit with separate first-person viewpoints;
- vehicle physics, handbrake, drifting and counter-steering;
- roadbook, checkpoints, penalties and crash recovery;
- two stages: forest and rain;
- damage, particles, tire marks and water effects;
- procedural engine, tire, impact and ambience audio;
- automated probe scripts for local and network checks.

### Download and run

The ready-to-run Windows build is available in [Releases](https://github.com/woneshot/blind-rally/releases/latest). Download and extract `Rally-Windows.zip`, then run `Rally.exe`. Keep `Rally.exe` and `Rally.pck` in the same folder.

### Run from source

1. Install **Godot 4.7.2**.
2. Import [`game/project.godot`](game/project.godot).
3. Press `F5`.

```powershell
godot --path game
```

Scene editing, controls and verification details are documented in [`game/EDITOR.md`](game/EDITOR.md) and [`game/QA.md`](game/QA.md).

### Build

The project uses the `Windows Desktop` preset and the standard Godot 4.7.2 Windows release template.

```powershell
Push-Location game
godot --headless --export-pack "Windows Desktop" "build/Rally.pck"
Copy-Item "$env:APPDATA\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe" "build/Rally.exe"
Pop-Location
```

### Project structure

| Path | Purpose |
| --- | --- |
| `game/project.godot` | Godot project configuration |
| `game/app/` | Main menu and entry point |
| `game/race/` | Race simulation and network mode |
| `game/vehicles/` | Vehicle, cockpit and exterior panels |
| `game/stages/` | Stages, roads, environment and route generator |
| `game/ui/`, `game/effects/` | UI, navigator map and visual effects |
| `game/assets/` | Models, audio and fonts |
| `checks/` | Probe scripts and verification captures |
| `game/QA.md`, `game/EDITOR.md` | Build, controls and editor documentation |
| `cockpit_model.py` | Cockpit model generator |

### Coursework

The completed coursework project is stored in [`docs/coursework`](docs/coursework) in PDF and DOCX formats. The report is in Russian.

## Русский

*Blind Rally · Перекличка · Лесное ралли* — кооперативный ралли-симулятор на **Godot 4.7.2**, в котором водитель и штурман работают как экипаж. Игра поддерживает локальный split-screen и сетевой режим через localhost/ENet, объёмную кабину, две разные роли, дорожную книгу штурмана, физику машины, повреждения, восстановление после аварии, финиш и повтор.

> Проект изначально разрабатывался локально в папке `ChatGPT/rally` и был перенесён в публичный GitHub-репозиторий 24 декабря 2026 года. Готовой истории коммитов в исходной папке не было, поэтому опубликована текущая версия проекта с новой историей Git.

### Возможности

- кооперативный экипаж: водитель и штурман;
- локальный split-screen и сетевой режим;
- 3D-кабина с отдельными точками обзора;
- физическая модель автомобиля, ручник, занос и контрруление;
- дорожная книга, промежуточные КП, штрафы и восстановление после аварии;
- две трассы: лесная и дождевая;
- эффекты повреждений, частиц, следов шин и погружения в воду;
- процедурная аудиосистема двигателя, шин, ударов и окружения;
- автоматические probe-скрипты для проверок локального и сетевого режима.

### Запуск готовой сборки

Готовая Windows-сборка находится в разделе [Releases](https://github.com/woneshot/blind-rally/releases/latest). Скачайте и распакуйте `Rally-Windows.zip`, затем запустите `Rally.exe`. Файлы `Rally.exe` и `Rally.pck` должны лежать рядом.

### Запуск из исходников

1. Установите **Godot 4.7.2**.
2. Импортируйте [`game/project.godot`](game/project.godot).
3. Нажмите `F5`.

```powershell
godot --path game
```

Подробности о сценах, управлении и проверках находятся в [`game/EDITOR.md`](game/EDITOR.md) и [`game/QA.md`](game/QA.md).

### Сборка

Проект использует пресет `Windows Desktop` и стандартный Windows release template Godot 4.7.2.

```powershell
Push-Location game
godot --headless --export-pack "Windows Desktop" "build/Rally.pck"
Copy-Item "$env:APPDATA\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe" "build/Rally.exe"
Pop-Location
```

### Структура

| Путь | Назначение |
| --- | --- |
| `game/project.godot` | Конфигурация Godot-проекта |
| `game/app/` | Главное меню и точка входа |
| `game/race/` | Симуляция заезда и сетевой режим |
| `game/vehicles/` | Машина, кабина и наружные панели |
| `game/stages/` | Трассы, дороги, окружение и генератор маршрута |
| `game/ui/`, `game/effects/` | Интерфейс, карта штурмана и визуальные эффекты |
| `game/assets/` | Модели, звуки и шрифты |
| `checks/` | Probe-скрипты и кадры проверок |
| `game/QA.md`, `game/EDITOR.md` | Описание сборки, управления и редактора |
| `cockpit_model.py` | Генератор модели кабины |

### Курсовой проект

Готовый курсовой проект сохранён в [`docs/coursework`](docs/coursework) в форматах PDF и DOCX.
