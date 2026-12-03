# Arch Linux + [Caelestia|Mandara]

Набор установочных скриптов для Arch Linux. Проект подготавливает рабочую систему с Wayland-окружением, видеодрайверами, инструментами разработки, играми и виртуализацией.

## Варианты окружения

### Caelestia + Hyprland

![Caelestia shell](https://github.com/user-attachments/assets/0840f496-575c-4ca6-83a8-87bb01a85c5f)

Caelestia — оболочка на базе Quickshell для Hyprland. Она объединяет панель, лаунчер, виджеты, быстрые настройки, медиауправление и интеграцию с системными сервисами. Установщик также настраивает greetd/ReGreet, шрифты, звук, инструменты разработки, Docker, игровые пакеты и libvirt.

```bash
git clone https://github.com/skadi-project/arch-install.git
cd arch-install
chmod +x install_caelestia.sh
./install_caelestia.sh
```

Подробная инструкция — [README_caelestia.md](README_caelestia.md). Установка рядом с Windows — [README_caelestia_dualboot.md](README_caelestia_dualboot.md).

### Mandara + Mango

![Mandara desktop](https://thehamdiz.github.io/mandara/docs/screenshots/hero.webp)

Mandara — готовая desktop shell с compositor Mango. Она предоставляет панель, часы, список задач, календарь, виджеты, док, launcher и системные панели. Установщик дополнительно ставит приложения, инструменты разработки, видеодрайверы, Docker, игровые пакеты, libvirt и AUR-пакеты.

```bash
git clone https://github.com/skadi-project/arch-install.git
cd arch-install
chmod +x install_mandara.sh
./install_mandara.sh
```

Подробная инструкция — [README_mandara.md](README_mandara.md). Установка рядом с Windows — [README_mandara_dualboot.md](README_mandara_dualboot.md).

## Установка рядом с Windows (dual-boot)

Для компьютеров, где Arch ставится рядом с уже установленной Windows, есть отдельные пошаговые инструкции для каждой оболочки. Они описывают только dual-boot и синхронизацию времени, а затем отправляют на запуск установочного скрипта.

| Оболочка  | Инструкция                                                         |
| --------- | ------------------------------------------------------------------ |
| Caelestia | [README_caelestia_dualboot.md](README_caelestia_dualboot.md)       |
| Mandara   | [README_mandara_dualboot.md](README_mandara_dualboot.md)           |

Что в них разобрано:

- режимы BIOS (MBR), UEFI и UEFI + Secure Boot, выбор сценария по размеру ESP Windows;
- подготовка Windows: BitLocker, быстрый запуск и гибернация, освобождение места;
- явные команды разметки (`fdisk`), форматирования и монтирования без потери данных Windows;
- загрузчики GRUB и systemd-boot (в том числе с `sbctl` и ключами Microsoft); другие загрузчики описаны отдельно в [BOOTLOADERS.md](BOOTLOADERS.md);
- синхронизация времени между Windows и Linux, чтобы часы не «слетали»;
- выбор системы при загрузке, порядок загрузки и типичные неполадки.

Установочные скрипты разметкой и загрузчиком не занимаются: сначала установите Arch по dual-boot инструкции, затем запустите скрипт своей оболочки. Если GRUB и systemd-boot не подходят, выберите другой загрузчик по руководству [BOOTLOADERS.md](BOOTLOADERS.md).

## Дополнительные руководства

Два отдельных справочника не привязаны к конкретной оболочке и подходят обоим вариантам окружения.

### Выбор загрузчика: [BOOTLOADERS.md](BOOTLOADERS.md)

В основных и dual-boot инструкциях подробно разобраны GRUB и systemd-boot. Если они не подходят, в [BOOTLOADERS.md](BOOTLOADERS.md) описаны остальные варианты для Arch Linux:

- сравнительная таблица загрузчиков: режимы BIOS/UEFI, поддержка файловых систем, Secure Boot, UKI, снапшоты Btrfs, сложность настройки;
- пошаговая установка systemd-boot, GRUB 2, rEFInd, Limine, EFISTUB/UKI без загрузчика и Syslinux/extlinux;
- для каждого загрузчика: чистая установка, что делать, если уже стоят другие загрузчики (порядок загрузки, `efibootmgr`, запись для Windows), и схема dual-boot с Secure Boot;
- общий блок Secure Boot на `sbctl` (ключи, подпись, ключи Microsoft);
- выбор точки монтирования ESP: `/boot` для отдельного ESP и `/efi` + XBOOTLDR для общего ESP с Windows;
- общие замечания по dual-boot: BitLocker, быстрый запуск, время, сертификаты Microsoft;
- таблица «что выбрать» по сценариям.

Руководство дополняет основные инструкции и не заменяет их: разметку диска, форматирование и установку базовой системы по-прежнему выполняйте по `README_*.md` и `README_*_dualboot.md`. Примеры в нём даны для UEFI + GPT (кроме BIOS-вариантов) и выполняются из `arch-chroot`; детали зависят от версий пакетов, поэтому сверяйтесь с Arch Wiki.

### Настройка мыши: [MOUSE.md](MOUSE.md)

[MOUSE.md](MOUSE.md) — руководство по настройке (в первую очередь игровой) мыши в Arch Linux на Wayland и Xorg:

- как устроены три уровня настройки: железо мыши, драйвер/libinput, композитор или игра;
- универсальная настройка через libratbag и Piper (DPI, частота опроса, кнопки, подсветка, профили в памяти мыши);
- утилиты производителей: Solaar (Logitech), OpenRazer (Razer), rivalcfg (SteelSeries), ckb-next (Corsair);
- права доступа и udev-правила;
- отключение программного ускорения (профиль `flat`) в разных композиторах и окружениях: MangoWM, Sway, Hyprland, niri, River, labwc, Wayfire, Weston, GNOME, KDE Plasma, COSMIC и Xorg, а также настройка конкретного устройства;
- выбор DPI и частоты опроса, переназначение кнопок и макросы (`input-remapper`);
- нюансы игр под Steam, Proton и Wine: raw input, XWayland, Gamescope, GameMode;
- подсветка, энергосбережение USB и таблица диагностики.

Для Mandara + Mango параметры мыши лежат в `~/.config/mango/config.conf`, для Caelestia + Hyprland пользовательские настройки Hyprland задаются в `~/.config/caelestia/hypr-user.lua` (подробнее в разделах «Настройка мыши» основных инструкций).

## Выбор видеодрайвера

Оба установщика определяют производителей видеокарт по PCI ID и поддерживают интерактивный выбор.

```bash
# Автоопределение
./install_caelestia.sh

# Явный выбор NVIDIA
GPU_MODE=nvidia ./install_mandara.sh

# Гибридная графика, например Intel + NVIDIA
GPU_MODE=all ./install_caelestia.sh

# Пропустить установку видеодрайверов
GPU_MODE=skip ./install_mandara.sh
```

Поддерживаются режимы `auto`, `ask`, `amd`, `intel`, `nvidia`, `all` и `skip`. Для NVIDIA скрипт выбирает `nvidia-open-dkms` или `nvidia-dkms` по тексту `lspci`. Проверьте совместимость модели и доступность пакета.

## Дополнительные режимы

`--dry-run` не является полностью безопасным предпросмотром: он не выполняет часть вызовов `pacman` и `systemctl`, но всё ещё может запросить `sudo`, изменить `multilib`, запускать `rustup`, `makepkg`, `paru`, `caelestia install` и внешний установщик Mandara. Не используйте его на системе, которую нельзя изменять.

```bash
# Показать справку
./install_caelestia.sh --help
```

Установщики запускаются от обычного пользователя с правами `sudo`. Подробный журнал сохраняется в `~/arch-install-<дата-время>.log`.

## Решение проблем

Если установка или запуск окружения прошли не так, как ожидалось, загляните в [TROUBLESHOOTING.md](TROUBLESHOOTING.md). Для dual-boot типичные неполадки (порядок загрузки, время, выбор системы) разобраны в соответствующих инструкциях выше. Подробный журнал установки находится в `~/arch-install-<дата-время>.log`, приложите его к описанию проблемы.

## Состав проекта

```text
.
├── install_caelestia.sh          # установка Caelestia + Hyprland
├── install_mandara.sh            # установка Mandara + Mango
├── README.md
├── BOOTLOADERS.md                # выбор и установка загрузчиков
├── MOUSE.md                      # настройка мыши в разных композиторах
├── README_caelestia.md
├── README_caelestia_dualboot.md
├── README_mandara.md
├── README_mandara_dualboot.md
├── TROUBLESHOOTING.md
├── caelestia/
│   ├── hypr-vars.lua
│   └── hypr-user.lua
├── mandara/
│   ├── fastfetch/config.jsonc
│   ├── fish/config.fish
│   ├── foot/foot.ini
│   └── mango/config.conf
└── docs/
    └── images/                   # изображения для документации
```

Описание:

- [install_caelestia.sh](install_caelestia.sh) — установка Caelestia и Hyprland.
- [install_mandara.sh](install_mandara.sh) — установка Mandara и Mango.
- [README_caelestia.md](README_caelestia.md) — подробная инструкция для Caelestia.
- [README_mandara.md](README_mandara.md) — подробная инструкция для Mandara.
- [README_caelestia_dualboot.md](README_caelestia_dualboot.md) — установка Arch рядом с Windows и синхронизация времени (Caelestia).
- [README_mandara_dualboot.md](README_mandara_dualboot.md) — установка Arch рядом с Windows и синхронизация времени (Mandara).
- [TROUBLESHOOTING.md](TROUBLESHOOTING.md) — разбор типичных проблем и их решений.
- [BOOTLOADERS.md](BOOTLOADERS.md) — сравнение и установка загрузчиков (systemd-boot, GRUB, rEFInd, Limine, UKI/EFISTUB, Syslinux), в том числе для dual-boot и Secure Boot.
- [MOUSE.md](MOUSE.md) — настройка мыши: DPI, частота опроса, кнопки, подсветка, отключение ускорения в MangoWM, Sway, Hyprland, niri, River, labwc, Wayfire, Weston, GNOME, KDE, COSMIC и Xorg.
- [caelestia/](caelestia/) — локальные конфигурационные файлы Caelestia (`hypr-vars.lua`, `hypr-user.lua`); копируются в `~/.config/caelestia/` (подробности в [README_caelestia.md](README_caelestia.md)).
- [mandara/](mandara/) — конфигурационные файлы Mandara: `foot/foot.ini`, `fish/config.fish`, `fastfetch/config.jsonc`, `mango/config.conf`. `mandara/foot/foot.ini` копируется в `~/.config/foot/foot.ini` (существующий файл сохраняется в резервную копию); остальные файлы и порядок их применения описаны в [README_mandara.md](README_mandara.md).
- [docs/](docs/) — вспомогательные материалы документации (`docs/images/` со скриншотами).

## Общие возможности

- автоматическое включение `multilib`;
- выбор драйверов AMD, Intel и NVIDIA;
- поддержка гибридной графики;
- Hyprland, Wayland и системные компоненты;
- greetd/ReGreet в варианте Caelestia;
- инструменты C++, Rust и Web-разработки;
- Docker в обоих вариантах;
- Steam, Wine, Lutris, Gamescope и MangoHud;
- QEMU/KVM, libvirt и virt-manager;
- AUR-пакеты через `paru`;
- инструкции по установке рядом с Windows (BIOS, UEFI, Secure Boot);
- руководство по выбору и установке других загрузчиков: rEFInd, Limine, UKI/EFISTUB, Syslinux;
- руководство по настройке игровой мыши в разных Wayland-композиторах и Xorg;
- ZeroTier, синхронизация времени (`systemd-timesyncd`) и периодический TRIM;
- готовые конфиги терминала foot, оболочки fish, fastfetch и compositor Mango в варианте Mandara.

## Ссылки

- [Caelestia shell](https://github.com/caelestia-dots/shell)
- [Mandara](https://github.com/theHamdiz/mandara)
- [Hyprland](https://github.com/hyprwm/Hyprland)
- [Arch Linux Installation Guide](https://wiki.archlinux.org/title/Installation_guide)
- [Arch Wiki: Dual boot with Windows](https://wiki.archlinux.org/title/Dual_boot_with_Windows)
- [Arch Wiki: Arch boot process (загрузчики)](https://wiki.archlinux.org/title/Arch_boot_process#Boot_loader)
- [Arch Wiki: Mouse acceleration](https://wiki.archlinux.org/title/Mouse_acceleration)
- [libratbag](https://github.com/libratbag/libratbag) и [Piper](https://github.com/libratbag/piper)
