<div align="center">
  <img src="game/assets/branding/rally_icon.svg" width="96" alt="Blind Rally">
  <h1>Blind Rally · Перекличка · Лесное ралли</h1>
  <p><strong>Co-op rally simulator where driver and navigator work as one crew</strong><br/>
  <em>Кооперативный ралли-симулятор, где водитель и штурман работают как один экипаж</em></p>
  <p>
    <img src="https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white" alt="Godot 4.7.2">
    <img src="https://img.shields.io/badge/GDScript-3D-355570" alt="GDScript">
    <img src="https://img.shields.io/badge/Co--op-2%20Players-2E8B57" alt="Co-op">
    <img src="https://img.shields.io/badge/Networking-ENet-4A90E2" alt="ENet">
  </p>
</div>

## Overview · Обзор

**Blind Rally** is a cooperative rally simulator built with **Godot 4.7.2**. One player drives while the other reads the roadbook and calls the route; the game supports local split-screen and LAN play over ENet.

**Blind Rally** — кооперативный ралли-симулятор на **Godot 4.7.2**: водитель и штурман проходят трассу как экипаж. Поддерживаются локальный split-screen и сетевой режим через ENet.

## Highlights · Что внутри

- **Two-player crew** — driver and navigator roles with separate views and responsibilities  
  *Экипаж из двух игроков — отдельные роли, обзоры и задачи водителя и штурмана*
- **Driving model** — handbrake, drifting, counter-steering, damage and crash recovery  
  *Модель вождения — ручник, занос, контрруление, повреждения и восстановление после аварии*
- **Rally systems** — roadbook, checkpoints, penalties and finish/retry flow  
  *Раллийные системы — дорожная книга, КП, штрафы, финиш и повтор*
- **Two stages** — forest and rain routes with particles, tire tracks and water effects  
  *Две трассы — лесная и дождевая, с частицами, следами шин и эффектами воды*
- **Procedural audio** — engine, tires, impacts and environment synthesized in code  
  *Процедурный звук — двигатель, шины, удары и окружение, синтезируемые в коде*
- **Automated checks** — local and network probe scripts under `checks/`  
  *Автопроверки — локальные и сетевые probe-скрипты в `checks/`*

## Run · Запуск

**From source / Из исходников:** install **Godot 4.7.2**, open `game/project.godot` and press `F5`.

```bash
godot --path game
```

**Windows export / Экспорт под Windows:** use the `Windows Desktop` export preset; keep `Rally.exe` and `Rally.pck` next to each other.

## Structure · Структура

| Path | Purpose · Назначение |
| --- | --- |
| `game/app/` | Main menu and entry point · Главное меню и точка входа |
| `game/race/` | Race simulation and networking · Логика заезда и сеть |
| `game/vehicles/` | Vehicle, cockpit and exterior panels · Машина, кабина и панели |
| `game/stages/` | Tracks, environment and route generator · Трассы, окружение и генератор маршрута |
| `game/ui/`, `game/effects/` | Interface, navigator map and effects · Интерфейс, карта штурмана и эффекты |
| `checks/` | Probe scripts and verification captures · Probe-скрипты и кадры проверок |

## Docs · Документация

- [Full Russian documentation / Полное описание на русском](README.ru.md)
- [Editor notes / Заметки редактора](game/EDITOR.md)
- [QA and checks / Проверки](game/QA.md)
- [Coursework documents / Курсовой проект](docs/coursework)
