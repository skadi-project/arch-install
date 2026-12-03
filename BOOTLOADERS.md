# Загрузчики Linux (systemd) и руководство по установке для Arch Linux

Содержание:
1. Сравнительная таблица загрузчиков
2. Допущения и подготовка
3. Общий блок Secure Boot (sbctl)
4. Руководства по каждому загрузчику
5. Общие замечания для dualboot с Windows
6. Что выбрать

> Детали (поддержка Secure Boot, форматы конфигурации) зависят от версии и дистрибутива. Перед применением сверяйтесь с Arch Wiki.

---

## 1. Сравнительная таблица

| Параметр | **GRUB 2** | **systemd-boot** | **rEFInd** | **Limine** | **EFISTUB / UKI напрямую** | **Syslinux / extlinux** |
|---|---|---|---|---|---|---|
| Режим загрузки | BIOS + UEFI | Только UEFI | Только UEFI | BIOS + UEFI | Только UEFI | BIOS (UEFI ограниченно) |
| Конфигурация | `grub.cfg`, генерируется `grub-mkconfig` | `loader.conf` + записи BLS (Type #1) | `refind.conf`, автообнаружение | `limine.conf` | Записи в NVRAM (`efibootmgr`) | `syslinux.cfg` / `extlinux.conf` |
| Чтение ФС загрузчиком | ext4, XFS, Btrfs, FAT, часть ZFS и др. | Только ESP/XBOOTLDR (FAT) | Через подгружаемые EFI-драйверы ФС | FAT, ext2/3/4, ISO9660 | Только ESP (FAT), читает firmware | FAT, ext, Btrfs, XFS |
| Меню / интерфейс | Текстовое и графическое, консоль GRUB | Минималистичное текстовое | Графическое, с иконками | Текстовое/графическое | Нет (опционально меню firmware) | Простое текстовое |
| Secure Boot | Да, через shim или свои ключи | Свои ключи (`sbctl`) или shim+MOK | shim+MOK или свои ключи | Свои ключи или хэш конфига | Лучший вариант: подписанный UKI | Практически нет |
| Поддержка UKI | Ограниченно (chainload) | Да, нативно (`systemd-stub`) | Да | Да | Это и есть UKI | Нет |
| Chainload других ОС | Да | Через EFI-записи ESP | Да, отлично | Да | Нет | Да, ограниченно |
| Снапшоты Btrfs в меню | Да (`grub-btrfs`) | Через внешние скрипты | Частично | Через скрипты/хуки | Нет | Нет |
| Сложность настройки | Высокая | Низкая | Низкая–средняя | Низкая | Минимальная | Низкая |
| Размер/ресурсы | Самый тяжёлый | Очень лёгкий | Лёгкий | Очень лёгкий | Нет загрузчика | Лёгкий |
| Интеграция с systemd | Через `blscfg` (Fedora) | Нативная: `bootctl`, `kernel-install` | Слабая | Слабая | `ukify`, `systemd-stub` | Нет |
| Актуальность | Активно развивается | Активно развивается | Развивается медленно | Активно развивается | Активно развивается | Практически заморожен |
| Типичное применение | Debian, Ubuntu, Fedora, RHEL, openSUSE | Arch, Pop!_OS, NixOS, современные UEFI-системы | Dual-boot, красивое меню | Arch-производные, минимализм | Серверы, встраиваемые, UKI-подход | Старые BIOS-системы, live-образы |

---

## 2. Допущения и подготовка

- UEFI, GPT, команды выполняются из `arch-chroot`.
- UUID корневого раздела: `ROOT_UUID=$(findmnt -no UUID /)`
- Микрокод: `intel-ucode` или `amd-ucode` (в примерах `intel-ucode`).

### Куда монтировать ESP

- **ESP отдельный, свой (чистая система):** монтируйте в `/boot`. Ядра лежат на ESP, всё работает без доп. настроек. Размер от 512 МБ, лучше 1 ГБ.
- **ESP общий с Windows (обычно 100–260 МБ):** монтируйте в `/efi`, а `/boot` оставьте на корневой ФС (подходит GRUB) или вынесите в отдельный раздел XBOOTLDR (для systemd-boot и других загрузчиков, читающих только FAT).

---

## 3. Общий блок Secure Boot (sbctl)

Используется во всех разделах ниже, где нужен Secure Boot.

```bash
pacman -S sbctl
# 1. В прошивке: Secure Boot → сбросить ключи / перевести в Setup Mode
sbctl status                 # Setup Mode: Enabled
sbctl create-keys
sbctl enroll-keys -m         # -m сохраняет ключи Microsoft (Windows, OptionROM видеокарт)
# 2. Подписать файлы нужного загрузчика: sbctl sign -s <файл>
sbctl verify                 # всё должно быть signed
# 3. Перезагрузка, включить Secure Boot, проверить: sbctl status
```

Флаг `-s` сохраняет файл в базу, и хук pacman из пакета `sbctl` переподписывает его при обновлениях.

---

## 4. Руководства по загрузчикам

### 4.1 systemd-boot

**Суть:** минималистичный загрузчик только для UEFI, нативно интегрирован с systemd. Читает только ESP/XBOOTLDR. Записи в формате BLS, поддерживает UKI. Автоматически находит Windows Boot Manager на своём ESP.

**Чистая установка (ESP в /boot):**

```bash
pacman -S intel-ucode
bootctl install
cat > /boot/loader/loader.conf <<EOF
default arch.conf
timeout 3
console-mode max
editor no
EOF
cat > /boot/loader/entries/arch.conf <<EOF
title   Arch Linux
linux   /vmlinuz-linux
initrd  /intel-ucode.img
initrd  /initramfs-linux.img
options root=UUID=$ROOT_UUID rw
EOF
systemctl enable systemd-boot-update.service
```

Для схемы ESP в `/efi` + XBOOTLDR в `/boot`:
`bootctl --esp-path=/efi --boot-path=/boot install`

**Если уже стоят другие загрузчики:**

- `bootctl install` добавит свою запись и поставит её первой, остальные не удаляются. Порядок меняется командой `efibootmgr -o XXXX,YYYY`.
- Чтобы добавить GRUB в меню, создайте `/boot/loader/entries/grub.conf`:
  ```
  title GRUB
  efi   /EFI/GRUB/grubx64.efi
  ```
- Старый загрузчик удаляется так: `efibootmgr -b XXXX -B`, затем удалите его каталог в `EFI/`.

**Dualboot + Secure Boot:**

1. Windows ставится первым, поэтому ESP общий. Ядра храните на XBOOTLDR или создайте отдельный ESP побольше.
2. Выполните блок sbctl и подпишите:
   ```bash
   sbctl sign -s /boot/EFI/systemd/systemd-bootx64.efi
   sbctl sign -s /boot/EFI/BOOT/BOOTX64.EFI
   sbctl sign -s /boot/vmlinuz-linux
   sbctl sign -s -o /usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed /usr/lib/systemd/boot/efi/systemd-bootx64.efi
   ```
   Последняя строка нужна, чтобы `bootctl update` ставил уже подписанный файл.
3. Windows Boot Manager подписан Microsoft и работает благодаря `enroll-keys -m`.

---

### 4.2 GRUB 2

**Суть:** самый универсальный (BIOS и UEFI, множество ФС, шифрованный `/boot`). Умеет os-prober и снапшоты Btrfs. Самая сложная конфигурация и самая слабая модель Secure Boot.

**Чистая установка:**

```bash
pacman -S grub efibootmgr os-prober intel-ucode
grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=GRUB
grub-mkconfig -o /boot/grub/grub.cfg
```

Для BIOS: `grub-install --target=i386-pc /dev/sdX`

**Если уже стоят другие загрузчики:**

- Используйте уникальный `--bootloader-id`, чтобы не затереть чужую запись.
- В `/etc/default/grub` раскомментируйте `GRUB_DISABLE_OS_PROBER=false`, затем запустите `grub-mkconfig -o /boot/grub/grub.cfg`. Лучше делать это уже из загруженной системы, а не из chroot.
- Порядок загрузки правится через `efibootmgr -o`.

**Dualboot + Secure Boot:**

```bash
grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=GRUB \
  --modules="tpm" --disable-shim-lock
grub-mkconfig -o /boot/grub/grub.cfg
# блок sbctl, затем:
sbctl sign -s /efi/EFI/GRUB/grubx64.efi
sbctl sign -s /boot/vmlinuz-linux
```

Ограничение: `grub.cfg` не подписывается, поэтому защита слабее, чем у UKI. Альтернатива: `shim-signed` из AUR и MOK.

---

### 4.3 rEFInd

**Суть:** графический менеджер загрузки с автообнаружением ядер и ОС. Лучший вариант для визуального dualboot. Читает ФС через EFI-драйверы.

**Чистая установка (ESP в /boot):**

```bash
pacman -S refind
refind-install
# если NVRAM недоступна (например, в chroot): refind-install --usedefault /dev/sdXY
```

Скрипт создаёт `/boot/refind_linux.conf` с параметрами ядра. Проверьте там `root=UUID=...` и добавьте микрокод: `initrd=/intel-ucode.img initrd=/initramfs-linux.img`.

**Если уже стоят другие загрузчики:** `refind-install` не трогает чужие каталоги и обнаружит Windows, GRUB и другие загрузчики на ESP автоматически. Остальные записи останутся доступны из меню rEFInd.

**Dualboot + Secure Boot:**

```bash
# блок sbctl, затем:
sbctl sign -s /efi/EFI/refind/refind_x64.efi
sbctl sign -s /efi/EFI/refind/drivers_x64/*.efi
sbctl sign -s /boot/vmlinuz-linux
```

Пути зависят от точки монтирования ESP. Файл `refind_x64.efi` после обновления пакета нужно переустанавливать (`refind-install`), иначе подпись слетит, а новая версия не подпишется автоматически.

---

### 4.4 Limine

**Суть:** лёгкий загрузчик, BIOS и UEFI, простой конфиг, активно развивается. Автообнаружения нет, записи пишутся вручную.

**Чистая установка (UEFI, ESP в /boot):**

```bash
pacman -S limine efibootmgr
mkdir -p /boot/EFI/limine
cp /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/
efibootmgr --create --disk /dev/sdX --part N --label "Limine" \
  --loader '\EFI\limine\BOOTX64.EFI' --unicode
cat > /boot/EFI/limine/limine.conf <<EOF
timeout: 3

/Arch Linux
    protocol: linux
    path: boot():/vmlinuz-linux
    cmdline: root=UUID=$ROOT_UUID rw
    module_path: boot():/intel-ucode.img
    module_path: boot():/initramfs-linux.img
EOF
```

Для BIOS: `limine bios-install /dev/sdX` и копирование `limine-bios.sys` в `/boot/limine/`. Файл `BOOTX64.EFI` нужно копировать вручную после обновления пакета (удобно сделать pacman-хук).

**Если уже стоят другие загрузчики:** добавьте запись в NVRAM командой `efibootmgr` (как выше) и сделайте её первой. Для Windows и прочих добавьте в конфиг:

```
/Windows
    protocol: efi
    path: guid(<PARTUUID ESP>):/EFI/Microsoft/Boot/bootmgfw.efi
```

**Dualboot + Secure Boot:** защищается конфиг. Запишите хэш конфига внутрь EFI-файла и подпишите его:

```bash
limine enroll-config /boot/EFI/limine/BOOTX64.EFI $(b2sum /boot/EFI/limine/limine.conf | cut -d' ' -f1)
# блок sbctl, затем:
sbctl sign -s /boot/EFI/limine/BOOTX64.EFI
```

Ядро Limine загружает сам, а не прошивка, поэтому его целостность обеспечивается хэшем в записи (`path: boot():/vmlinuz-linux#<b2sum>`). После каждого изменения конфига и обновления ядра хэши нужно пересчитывать. Это неудобно, и для Secure Boot такой загрузчик подходит хуже других.

---

### 4.5 EFISTUB / UKI без загрузчика

**Суть:** ядро и initramfs (в виде UKI: единый подписанный `.efi`) запускаются прямо из прошивки. Самая короткая цепочка доверия и самая простая интеграция с Secure Boot и TPM. Меню выбора только у прошивки (F12).

**Чистая установка (ESP в /boot или /efi):**

```bash
pacman -S efibootmgr
echo "root=UUID=$ROOT_UUID rw" > /etc/kernel/cmdline
```

В `/etc/mkinitcpio.d/linux.preset` раскомментируйте `default_uki="/efi/EFI/Linux/arch-linux.efi"`, а строку `default_image` закомментируйте. Затем:

```bash
mkdir -p /efi/EFI/Linux
mkinitcpio -P
efibootmgr --create --disk /dev/sdX --part N --label "Arch Linux" \
  --loader '\EFI\Linux\arch-linux.efi' --unicode
```

Альтернатива без UKI:
`--loader /vmlinuz-linux --unicode "root=UUID=$ROOT_UUID rw initrd=\initramfs-linux.img"`

**Если уже стоят другие загрузчики:** они остаются нетронутыми, вы просто добавляете ещё одну запись NVRAM. Порядок меняйте так: `efibootmgr -o`. Однократная загрузка в другую ОС: `efibootmgr -n XXXX`. Файлы UKI в `EFI/Linux/` также автоматически находит systemd-boot.

**Dualboot + Secure Boot:** лучший вариант по защищённости.

```bash
# блок sbctl, затем:
sbctl sign -s /efi/EFI/Linux/arch-linux.efi
```

Хук `sbctl` переподписывает UKI после каждой пересборки. Windows запускается через меню прошивки или `efibootmgr -n`. Это единственный минус схемы.

---

### 4.6 Syslinux / extlinux

**Суть:** практически не развивается, подходит только для старого BIOS. UEFI-режим и Secure Boot не рекомендуются.

**Чистая установка (BIOS):**

```bash
pacman -S syslinux
syslinux-install_update -iam    # копирует файлы, ставит загрузчик, ставит флаг boot, пишет MBR
```

Для GPT нужен атрибут `legacy_boot` на разделе: `sgdisk /dev/sdX --attributes=N:set:2`. Затем отредактируйте `/boot/syslinux/syslinux.cfg`:

```
LABEL arch
    LINUX ../vmlinuz-linux
    INITRD ../intel-ucode.img,../initramfs-linux.img
    APPEND root=UUID=<UUID> rw
```

**Если уже стоят другие загрузчики:** установка перезапишет MBR, GRUB и другие загрузчики в MBR перестанут запускаться. Другую ОС можно подключить через `chain.c32`:

```
LABEL win
    COM32 chain.c32
    APPEND hd0 1
```

**Dualboot + Secure Boot:** не поддерживается. Используйте один из вариантов выше.

---

## 5. Общие замечания для dualboot с Windows

- **BitLocker:** смена ключей Secure Boot меняет значения PCR в TPM, и Windows запросит ключ восстановления. Сохраните его заранее.
- **Fast Startup и гибернация** в Windows отключите, иначе ФС Windows будут смонтированы как «грязные».
- **Время:** Windows хранит локальное время, Linux по умолчанию UTC. Выполните `timedatectl set-local-rtc 1` или настройте Windows на UTC.
- **Сертификаты Microsoft:** в 2026 году Microsoft переходит на сертификаты CA 2023, а часть сертификатов 2011 года истекает. На практике прошивки срок действия не проверяют, но на новых или обновлённых системах проверьте, что в базе db есть актуальные ключи (`sbctl status`, `sbctl enroll-keys -m`). Свежих данных по этому вопросу не проверялось.

---

## 6. Что выбрать

| Сценарий | Рекомендация |
|---|---|
| Простая UEFI-система, чистый Arch | systemd-boot |
| Максимум защиты (SB + TPM) | UKI + sbctl (прямо или через systemd-boot) |
| Dualboot с Windows, нужно красивое меню | rEFInd |
| Dualboot, максимум совместимости, BIOS/шифрованный `/boot` | GRUB |
| Минимализм, BIOS+UEFI | Limine |
| Старое железо без UEFI | GRUB (Syslinux только при необходимости) |
