# Darksidebar-11 (Русская документация)

<p align="center">
  <img src="assets/preview-ru.png" alt="Darksidebar-11 Preview (RU)" width="240" />
</p>

<p align="center">
  <b>Современная, аппаратно-ускоренная многофункциональная боковая панель для Rainmeter в Windows 11.</b>
</p>

<p align="center">
  <a href="https://github.com/Anilexis/Darksidebar-11/releases/latest"><img src="https://img.shields.io/github/v/release/Anilexis/Darksidebar-11?style=flat-square&color=00B4FF" alt="GitHub release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/лицензия-MIT-blue.svg?style=flat-square" alt="Лицензия: MIT"></a>
  <a href="https://www.rainmeter.net/"><img src="https://img.shields.io/badge/Rainmeter-5.0%2B-informational?style=flat-square" alt="Rainmeter 5.0+"></a>
  <img src="https://img.shields.io/badge/Windows-10%201903%2B%20%7C%2011%20x64-blue?style=flat-square" alt="Windows 10/11 x64">
</p>

---

<p align="center">
  <a href="README.md">English Version</a> • <b>Русская версия</b>
</p>

---

## 🚀 Возможности

- **🎨 Эстетика Dark Glass в стиле Windows 11:** Компактная ширина 240px, полупрозрачный темный фон (`#121212`, 86%), тонкая рамка 1px, векторные иконки `Meter=SVG`, нативный High-DPI и `!SetZoomFactor` в Rainmeter 5.0.
- **🕒 Высокоточные аналоговые часы:** Плавные стрелки с настраиваемой толщиной и цифровая точность.
- **📅 Интерактивный календарь:** Сетка месяца (Пн/Вс первый день), индикатор сегодняшней даты, переключение месяцев, праздничные дни и запуск приложения календаря.
- **⛅ Погода Open-Meteo:** Текущие метеоданные и прогноз на 3 дня через нативный `WebParser JsonPointer` (без API-ключей), автоматический перенос слов для описаний из 2+ слов, автоопределение города по IP при первом запуске, поиск города и переключение °C / °F.
- **💾 Динамический монитор накопителей:** Автоматическое обнаружение всех локальных дисков ПК (C:, D:, и т.д.), отображение свободного места и полосы заполнения. Клик по строке открывает корень диска в Проводнике.
- **⚡ Нулевая нагрузка на процессор:** Встроенный `Measure=Registry` для модели CPU + NativeAOT in-process плагин (`NvBridge.dll`, .NET 8 x64) для температуры CPU Package, загрузки/температуры/VRAM NVIDIA GPU и FPS активной игры, а также автоматический fallback на встроенный `Measure=UsageMonitor` для видеокарт AMD и Intel.
- **🖥️ Интеллектуальная привязка к монитору:** Мгновенное позиционирование через Lua (`Align.lua`) по событию `OnDisplayMetricsChangeAction` и логическим координатам `[$Display...]`.
- **⚙️ Встроенное окно настроек (GUI):** Панель параметров (шестеренка в правом нижнем углу или ПКМ) с нативным полем ввода `Meter=TextEdit`, нативным UTF-8 (RU/EN) и энергосберегающим режимом `Invisible` (`Update=1000 | Invisible 10000`).

---

## 📦 Установка

### Вариант 1: Установка в 1 клик (.rmskin) — Рекомендуется

1. Скачайте свежий релиз **`Darksidebar-11-v2.0.7.rmskin`** со страницы [GitHub Releases](https://github.com/Anilexis/Darksidebar-11/releases/latest).
2. Дважды кликните по скачанному файлу.
3. В открывшемся стандартном установщике Rainmeter нажмите **Install**.
4. Панель сразу появится на вашем рабочем столе!

> **Требование:** Требуется **[Rainmeter 5.0.0](https://www.rainmeter.net/)** или выше (64-битная Windows 10 версии 1903+ или Windows 11). Rainmeter 4.5.x начиная с версии v2.0.0 не поддерживается.

---

### Вариант 2: Пакетный менеджер Scoop

Если вы используете [Scoop](https://scoop.sh/), вы можете установить и обновлять Darksidebar-11 из командной строки:

```powershell
# 1. Подключение бакета Darksidebar-11
scoop bucket add darksidebar https://github.com/Anilexis/Darksidebar-11

# 2. Установка скина
scoop install darksidebar-11

# 3. Обновление до новой версии в будущем
scoop update darksidebar-11
```

---

## ⚙️ Настройка панели

Нажмите на иконку **шестеренки** в правом нижнем углу панели или выберите пункт в контекстном меню:

- **Целевой монитор:** Выбор экрана для вывода (Основной, Дополнительный).
- **Расположение:** Привязка к правому или левому краю экрана.
- **Погода и город:** Поиск любого города мира или кнопка *Автоопределение города по IP*.
- **Единицы измерения:** Переключение шкалы температуры (°C / °F).
- **Календарь и часы:** Выбор первого дня недели (Понедельник / Воскресенье), толщина стрелок часов (Тонкие, Нормальные, Толстые).
- **Запуск программ:** Привязка стороннего календаря и погодного приложения при клике.
- **Язык интерфейса:** Мгновенное переключение между русским и английским языками.

---

## 🛠️ Сборка из исходников

Для самостоятельной компиляции плагина NativeAOT и сборки пакета `.rmskin`:

1. Клонируйте репозиторий:
   ```powershell
   git clone https://github.com/Anilexis/Darksidebar-11.git
   cd Darksidebar-11
   ```
2. Запустите сборщик:
   ```powershell
   .\build-package.ps1 -Version "2.0.7" -RebuildPlugin
   ```
   Готовый пакет `.rmskin` будет помещен в папку `dist/`.

---

## 📄 Лицензия

Распространяется под свободной лицензией [MIT License](LICENSE).
