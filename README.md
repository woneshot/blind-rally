# Blind Rally · Перекличка · Лесное ралли

**EN.** A cooperative rally simulator for driver and navigator, featuring split-screen, LAN play, pacenotes, car physics, damage and two weather-dependent stages in Godot 4.

**RU.** Кооперативный ралли-симулятор на **Godot 4.7.2**, где водитель и штурман проходят трассу как один экипаж.

## Возможности

- две роли с разными задачами: водитель и штурман;
- локальный split-screen и сетевой режим через localhost/ENet;
- объёмная кабина, две трассы и разные погодные условия;
- физическая модель автомобиля, ручник, занос и контрруление;
- дорожная книга, промежуточные КП, штрафы и восстановление после аварии;
- повреждения, частицы, следы шин, вода и процедурная аудиосистема;
- probe-скрипты для проверки локального и сетевого режима.

## Запуск из исходников

1. Установите **Godot 4.7.2**.
2. Импортируйте [`game/project.godot`](game/project.godot).
3. Нажмите `F5`.

```powershell
godot --path game
```

Инструкции по редактору, управлению и проверкам находятся в [`game/EDITOR.md`](game/EDITOR.md) и [`game/QA.md`](game/QA.md). Материалы курсового проекта сохранены в [`docs/coursework`](docs/coursework).

## Сборка

```powershell
Push-Location game
godot --headless --export-pack "Windows Desktop" "build/Rally.pck"
Copy-Item "$env:APPDATA\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe" "build/Rally.exe"
Pop-Location
```

## Структура

`game/app/` — меню и точка входа; `game/race/` — заезд и сеть; `game/vehicles/` — автомобиль и кабина; `game/stages/` — трассы и окружение; `game/ui/` и `game/effects/` — интерфейс, карта штурмана и эффекты; `checks/` — скрипты проверок; `cockpit_model.py` — генератор модели кабины.
