#!/usr/bin/env bash
# Скрипт установки пакетов для Arch Linux + Caelestia shell
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
  echo "Не запускай скрипт от root — он сам вызовет sudo где нужно." >&2
  exit 1
fi

show_help() {
  cat <<'EOF'
Использование: ./install_*.sh [параметры]

Параметры:
  --help                 показать эту справку
  --dry-run              показать команды, ничего не меняя в системе
  --gpu MODE             auto, ask, amd, intel, nvidia, all или skip

Переменные окружения:
  GPU_MODE=auto|ask|amd|intel|nvidia|all|skip
  DRY_RUN=1
  LOG_FILE=/path/to/install.log
  KERNEL_HEADERS=linux-headers
  NVIDIA_BRANCH=open|legacy580   (по умолчанию определяется по GPU)
  REPLACE_DM=1                   заменить уже включённый экран входа (sddm/gdm/ly) на greetd
EOF
}

DRY_RUN=${DRY_RUN:-0}
GPU_MODE=${GPU_MODE:-auto}
LOG_FILE=${LOG_FILE:-"$HOME/arch-install-$(date +%Y%m%d-%H%M%S).log"}

while (($#)); do
  case "$1" in
    --help) show_help; exit 0 ;;
    --dry-run) DRY_RUN=1 ;;
    --gpu) shift; GPU_MODE=${1:?--gpu requires a mode} ;;
    *) echo "Неизвестный параметр: $1" >&2; show_help >&2; exit 2 ;;
  esac
  shift
done

command -v sudo >/dev/null || { echo 'Нужен sudo.' >&2; exit 1; }
sudo -v
if [[ $DRY_RUN != 1 ]]; then
  exec > >(tee -a "$LOG_FILE") 2>&1
  # Держим sudo-тикет живым: долгая AUR-сборка (quickshell-git и др.) иначе может повиснуть на запросе пароля.
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) >/dev/null 2>&1 &
  KEEPALIVE_PID=$!
  trap 'status=$?; line=$LINENO; kill "$KEEPALIVE_PID" 2>/dev/null || true; if ((status != 0)); then echo "Ошибка в строке $line. Лог: $LOG_FILE" >&2; fi' EXIT
else
  echo "DRY_RUN=1: команды установки будут показаны, но не выполнены."
fi

run() {
  if [[ $DRY_RUN == 1 ]]; then printf '+'; printf ' %q' "$@"; printf '\n'; return 0; fi
  "$@"
}

warn() { printf 'ПРЕДУПРЕЖДЕНИЕ: %s\n' "$*" >&2; }

backup_file() {
  local file=$1
  if [[ -e $file && $DRY_RUN != 1 ]]; then
    local backup="${file}.backup.$(date +%Y%m%d-%H%M%S)"
    local suffix=1
    local -a cp_cmd=(cp)
    # sudo только там, где без него не записать (/etc)
    [[ -w ${file%/*} ]] || cp_cmd=(sudo cp)
    while [[ -e $backup ]]; do
      backup="${file}.backup.$(date +%Y%m%d-%H%M%S).${suffix}"
      suffix=$((suffix + 1))
    done
    "${cp_cmd[@]}" -a -- "$file" "$backup"
    echo "Резервная копия: $backup"
  fi
}

# Добавляет в массив $1 только те пакеты, которые реально есть в репозиториях.
add_if_available() {
  local -n _target=$1
  shift
  local pkg
  for pkg in "$@"; do
    if pacman -Si "$pkg" >/dev/null 2>&1; then
      _target+=("$pkg")
    else
      warn "пакет $pkg не найден в репозиториях — пропускаю"
    fi
  done
}

select_kernel_headers() {
  local kernel=${KERNEL_HEADERS:-} base pkgbase_file
  if [[ -n $kernel ]]; then echo "$kernel"; return; fi
  # pkgbase запущенного ядра (linux, linux-lts, linux-zen, linux-hardened, linux-cachyos...)
  pkgbase_file="/usr/lib/modules/$(uname -r)/pkgbase"
  if [[ -r $pkgbase_file ]]; then
    base=$(<"$pkgbase_file")
    if [[ -n $base ]]; then echo "${base}-headers"; return; fi
  fi
  case "$(uname -r)" in
    *-lts*) echo linux-lts-headers ;;
    *-zen*) echo linux-zen-headers ;;
    *-hardened*) echo linux-hardened-headers ;;
    *cachyos*) echo linux-cachyos-headers ;;
    *) echo linux-headers ;;
  esac
}

# Печатает ветку драйвера NVIDIA: open | legacy580 | unsupported
#   open       — Turing и новее (nvidia-open-dkms, основной репозиторий)
#   legacy580  — Maxwell/Pascal/Volta: драйвер 590+ их не поддерживает, нужна ветка 580xx из AUR
#   unsupported — Kepler/Fermi и старше
select_nvidia_branch() {
  local override=${NVIDIA_BRANCH:-} gpu_info
  if [[ -n $override ]]; then
    case "$override" in
      open|legacy580) echo "$override"; return ;;
      *) echo "NVIDIA_BRANCH должен быть open или legacy580" >&2; return 1 ;;
    esac
  fi
  gpu_info=$(LC_ALL=C lspci -nn 2>/dev/null | grep -Ei 'VGA|3D|Display' | grep -i 'NVIDIA' || true)
  if grep -Eq '\bG[MPV][0-9]{3}' <<< "$gpu_info"; then
    echo legacy580
  elif grep -Eq '\bG[KF][0-9]{3}' <<< "$gpu_info"; then
    echo unsupported
  else
    echo open
  fi
}

if [[ $DRY_RUN == 1 ]]; then
  PAC='echo pacman -S --needed --noconfirm'
  AUR='echo paru -S --needed --noconfirm'
else
  PAC='sudo pacman -S --needed --noconfirm'
  AUR='paru -S --needed --noconfirm'
fi

# Один сбойный AUR-пакет не должен обрывать весь скрипт: пробуем пачкой, затем по одному.
AUR_FAILED=()
NVIDIA_AUR_PACKAGES=()
GREETD_SKIPPED=0
aur_install() {
  (($#)) || return 0
  if $AUR "$@"; then return 0; fi
  warn "пакетная установка AUR не удалась, пробую по одному: $*"
  local pkg
  for pkg in "$@"; do
    $AUR "$pkg" || AUR_FAILED+=("$pkg")
  done
}

# ─────────────────────────────────────────────
# 1. Система, multilib, базовые инструменты сборки
# ─────────────────────────────────────────────
# multilib нужен для lib32-* (nvidia, steam, wine, gamemode, mangohud)
if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
  backup_file /etc/pacman.conf
  run sudo sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
  if [[ $DRY_RUN != 1 ]] && ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    echo 'Не удалось включить [multilib] в /etc/pacman.conf — включи вручную и перезапусти скрипт.' >&2
    exit 1
  fi
fi

run sudo pacman -Syu --noconfirm
$PAC base-devel git

# GPU_MODE: auto (default), ask, amd, intel, nvidia, all, skip.
install_gpu_drivers() {
  local mode=${GPU_MODE:-auto} pci='' vendor selected branch
  local -a detected=() vendors=() packages=()

  case "$mode" in
    auto|ask|all)
      $PAC pciutils
      if command -v lspci >/dev/null 2>&1; then
        pci=$(LC_ALL=C lspci -n)
      else
        warn 'lspci недоступен (dry-run без установленного pciutils) — определение GPU пропущено'
      fi
      while IFS= read -r vendor; do
        case "$vendor" in
          1002) detected+=(amd) ;;
          8086) detected+=(intel) ;;
          10de) detected+=(nvidia) ;;
        esac
      done < <(awk '$2 ~ /^03[[:xdigit:]][[:xdigit:]]:$/ {split($3, id, ":"); print tolower(id[1])}' <<< "$pci" | sort -u)
      printf 'Detected GPU vendors: %s\n' "${detected[*]:-none supported}"
      ;;
    amd|intel|nvidia|skip) ;;
    *) echo "Invalid GPU_MODE: $mode (auto, ask, amd, intel, nvidia, all, skip)" >&2; return 1 ;;
  esac

  if [[ $mode == auto ]]; then
    if ((${#detected[@]} == 1)); then
      mode=${detected[0]}
    else
      mode=ask
    fi
  fi

  if [[ $mode == ask ]]; then
    if [[ ! -t 0 ]]; then
      echo 'GPU selection needs a terminal. Set GPU_MODE=amd, intel, nvidia, all or skip.' >&2
      return 1
    fi
    local PS3='Select GPU drivers: '
    local -a choices=(amd intel nvidia)
    if ((${#detected[@]})); then choices+=(all); fi
    choices+=(skip)
    select selected in "${choices[@]}"; do
      if [[ -n $selected ]]; then
        mode=$selected
        break
      fi
      echo 'Select a menu number.' >&2
    done
    if [[ $mode == ask ]]; then
      echo 'GPU selection ended without a choice.' >&2
      return 1
    fi
  fi

  case "$mode" in
    skip) echo 'Skipping explicit GPU driver installation.'; return 0 ;;
    all)
      if ((${#detected[@]} == 0)); then
        echo 'No supported GPU vendors detected. Choose a driver explicitly or use GPU_MODE=skip.' >&2
        return 1
      fi
      vendors=("${detected[@]}")
      ;;
    *) vendors=("$mode") ;;
  esac

  if [[ " ${vendors[*]} " == *' amd '* || " ${vendors[*]} " == *' intel '* ]]; then
    packages+=(mesa lib32-mesa)
  fi
  for vendor in "${vendors[@]}"; do
    case "$vendor" in
      amd)
        packages+=(vulkan-radeon lib32-vulkan-radeon)
        # VDPAU убран из Mesa 25.3, VA-API-драйвер влился в mesa — отдельных пакетов может не быть
        add_if_available packages libva-mesa-driver mesa-vdpau
        ;;
      intel) packages+=(vulkan-intel lib32-vulkan-intel intel-media-driver) ;;
      nvidia)
        branch=$(select_nvidia_branch) || return 1
        case "$branch" in
          open)
            packages+=("$(select_kernel_headers)" nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings libva-nvidia-driver)
            ;;
          legacy580)
            # Maxwell/Pascal/Volta: драйвер ставится из AUR позже, когда появится paru
            packages+=("$(select_kernel_headers)" libva-nvidia-driver)
            NVIDIA_AUR_PACKAGES+=(nvidia-580xx-dkms nvidia-580xx-utils lib32-nvidia-580xx-utils nvidia-580xx-settings)
            ;;
          *)
            warn 'NVIDIA Kepler/Fermi и старше не поддерживаются актуальными драйверами (нужен AUR nvidia-470xx-dkms) — пропускаю'
            ;;
        esac
        ;;
    esac
  done
  printf 'GPU drivers (%s): %s\n' "${vendors[*]}" "${packages[*]}"
  if ((${#packages[@]})); then
    $PAC "${packages[@]}"
  fi

  if [[ " ${vendors[*]} " == *' nvidia '* ]]; then
    local config=/etc/modprobe.d/arch-install-nvidia.conf
    if [[ ! -e $config && ! -e /etc/modprobe.d/nvidia.conf ]]; then
      if [[ $DRY_RUN == 1 ]]; then
        echo "+ записать $config: options nvidia_drm modeset=1"
      else
        printf '%s\n' 'options nvidia_drm modeset=1' | sudo tee "$config" >/dev/null
      fi
    fi
    echo 'After reboot, check NVIDIA with nvidia-smi.'
  fi
  echo 'After reboot, check Vulkan with vulkaninfo --summary in your desktop session.'
}

install_gpu_drivers

# ─────────────────────────────────────────────
# 2. AUR-хелпер paru
# ─────────────────────────────────────────────
if ! paru --version >/dev/null 2>&1; then
  $PAC rustup
  run rustup default stable
  tmp=$(mktemp -d)
  run git clone https://aur.archlinux.org/paru.git "$tmp/paru"
  run bash -c 'cd "$1" && makepkg -si --noconfirm' _ "$tmp/paru"
  rm -rf "$tmp"
fi

# AUR-драйвер NVIDIA для Maxwell/Pascal/Volta (выбран в блоке GPU выше)
if ((${#NVIDIA_AUR_PACKAGES[@]})); then
  aur_install "${NVIDIA_AUR_PACKAGES[@]}"
fi

# ─────────────────────────────────────────────
# 3. Hyprland, Wayland и десктопное окружение
# ─────────────────────────────────────────────
$PAC hyprland uwsm xorg-xwayland xorg-xlsclients xorg-xwininfo \
  qt5-wayland qt6-wayland qt6-base qt6-declarative qt6-imageformats qt6-shadertools \
  glib2 glibc gcc-libs libpipewire aubio libqalculate pipewire wireplumber pipewire-pulse pavucontrol \
  networkmanager power-profiles-daemon brightnessctl ddcutil lm_sensors \
  libnotify grim slurp swappy wl-clipboard cliphist fuzzel dart-sass

# ─────────────────────────────────────────────
# 4. Шрифты
# ─────────────────────────────────────────────
$PAC noto-fonts noto-fonts-emoji ttf-nerd-fonts-symbols \
  ttf-jetbrains-mono-nerd ttf-cascadia-code-nerd

# ─────────────────────────────────────────────
# 4.1 Экран входа: greetd + ReGreet
# ─────────────────────────────────────────────
# greetd         — демон входа
# greetd-regreet — GTK4-greeter
# cage           — минимальный Wayland-композитор, в котором greeter запускается
# adw-gtk-theme, papirus-icon-theme
# nwg-look - для смены gtk тем
$PAC greetd greetd-regreet cage gtk4 adw-gtk-theme papirus-icon-theme nwg-look

# Курсор (Bibata) — может быть в AUR, paru разберётся
aur_install bibata-cursor-theme

# Конфиг greetd: запускаем ReGreet внутри cage
# -s  — разрешить переключение VT, -m last — только последний подключённый монитор
backup_file /etc/greetd/config.toml
run sudo tee /etc/greetd/config.toml >/dev/null <<'EOF'
[terminal]
vt = 1

[default_session]
command = "cage -s -m last -- regreet"
user = "greeter"
EOF

# Обои для экрана входа (положи свой файл сюда, если хочешь фон)
run sudo install -d -m 755 /usr/share/backgrounds
BG_LINE=""
if [[ -f /usr/share/backgrounds/greeter.jpg ]]; then
  BG_LINE=$'[background]\npath = "/usr/share/backgrounds/greeter.jpg"\nfit = "Cover"\n'
fi

# Конфиг ReGreet (темы можно менять — см. комментарии в конце скрипта)
backup_file /etc/greetd/regreet.toml
run sudo tee /etc/greetd/regreet.toml >/dev/null <<EOF
${BG_LINE}
[GTK]
application_prefer_dark_theme = true
theme_name = "adw-gtk3-dark"
icon_theme_name = "Papirus-Dark"
cursor_theme_name = "Bibata-Modern-Classic"
font_name = "JetBrainsMono Nerd Font 12"

[commands]
reboot = [ "systemctl", "reboot" ]
poweroff = [ "systemctl", "poweroff" ]
EOF

# Каталоги состояния и логов ReGreet (запоминание последнего пользователя/сессии)
run sudo systemd-tmpfiles --create 2>/dev/null || true

# Включаем greetd. --now не используем, чтобы не убить текущую сессию.
# Если уже включён другой DM (sddm, gdm, ly), сначала отключи его:
#   sudo systemctl disable sddm
# `systemctl enable greetd` падает, если display-manager.service уже указывает на другой DM,
# а set -e оборвал бы весь скрипт. Поэтому проверяем заранее.
current_dm=''
# readlink -f для несуществующего пути возвращает сам путь, поэтому сначала проверяем, что это симлинк
if [[ -L /etc/systemd/system/display-manager.service ]]; then
  current_dm=$(readlink -f /etc/systemd/system/display-manager.service || true)
fi
if [[ -n $current_dm && $current_dm != */greetd.service ]]; then
  if [[ ${REPLACE_DM:-0} == 1 ]]; then
    warn "заменяю включённый экран входа ($(basename "$current_dm")) на greetd"
    run sudo systemctl enable --force greetd.service
  else
    warn "уже включён другой экран входа ($(basename "$current_dm")) — greetd НЕ включаю."
    GREETD_SKIPPED=1
  fi
else
  run sudo systemctl enable greetd.service
fi

# ─────────────────────────────────────────────
# Добавление репозитория ArtCraft
# ─────────────────────────────────────────────
ARTCRAFT_KEY=2B76741B414AAD6CD33E631213A005C0B9D7C3ED
ARTCRAFT_INCLUDE='Include = /etc/pacman.d/artcraft.conf'
ARTCRAFT_KEYFILE=$(mktemp)

run sudo pacman-key --init
run curl -fsSL https://getartcraft.com/keys/artcraft.asc -o "$ARTCRAFT_KEYFILE"
run sudo pacman-key --add "$ARTCRAFT_KEYFILE"
# lsign именно по отпечатку: если в файле другой ключ, команда упадёт, и он останется недоверенным
run sudo pacman-key --lsign-key "$ARTCRAFT_KEY"
rm -f -- "$ARTCRAFT_KEYFILE"
run sudo curl -fsSL https://getartcraft.com/arch/artcraft.conf -o /etc/pacman.d/artcraft.conf

# Include подтягивает файл в текущую секцию pacman.conf; без собственного [заголовка]
# в artcraft.conf его строки попали бы в чужую секцию (например [multilib]).
if [[ $DRY_RUN != 1 ]] && ! grep -Eq '^\[[^]]+\]' /etc/pacman.d/artcraft.conf; then
  echo 'В /etc/pacman.d/artcraft.conf нет заголовка репозитория [имя] — подключение отменено.' >&2
  exit 1
fi
if ! grep -Fxq "$ARTCRAFT_INCLUDE" /etc/pacman.conf; then
  backup_file /etc/pacman.conf
  run sudo sh -c "printf '%s\\n' '$ARTCRAFT_INCLUDE' >> /etc/pacman.conf"
fi

# Без этого база нового репозитория не скачана, и artcraft-* дальше не найдутся
run sudo pacman -Syu --noconfirm

# ─────────────────────────────────────────────
# 5. Приложения и CLI-утилиты
# ─────────────────────────────────────────────
$PAC firefox foot fish bash neovim \
  thunar thunar-volman thunar-archive-plugin gvfs tumbler xarchiver 7zip unzip \
  btop nvtop ncdu inxi fastfetch \
  fd bat eza ripgrep fzf zoxide yazi jq \
  ffmpeg poppler resvg imagemagick \
  github-cli tmux lazygit obs-studio telegram-desktop qbittorrent \
  okular gimp veracrypt handbrake keepassxc vlc vlc-plugins-all \
  zerotier-one hardinfo2 nwg-look \
  artcraft-launcher photocraft pdfcraft wordcraft deckcraft gridcraft

# ─────────────────────────────────────────────
# 6. Разработка
# ─────────────────────────────────────────────
# C++
$PAC gcc clang cmake ninja make gdb lldb valgrind \
  ccache cppcheck clang-tools-extra boost fmt

# Rust
$PAC rustup rust-analyzer
run rustup default stable

# Web (vscode-*-languageserver заменены на vscode-langservers-extracted)
$PAC nodejs uv npm pnpm typescript typescript-language-server \
  eslint prettier
aur_install vscode-langservers-extracted

# Docker
$PAC docker docker-compose
run sudo systemctl enable --now docker
run sudo usermod -aG docker "$USER"

# ─────────────────────────────────────────────
# 7. Игры
# ─────────────────────────────────────────────
$PAC steam lutris wine-staging winetricks wine-mono wine-gecko gamescope \
  gamemode lib32-gamemode scx-scheds \
  mangohud lib32-mangohud goverlay \
  mesa-utils vulkan-tools s-tui

# ─────────────────────────────────────────────
# 8. Виртуализация (QEMU/KVM + libvirt)
# ─────────────────────────────────────────────
# --ask 4 автоматически соглашается заменить iptables на iptables-nft
run sudo pacman -S --needed --noconfirm --ask 4 \
  qemu-full libvirt virt-manager virt-viewer \
  dnsmasq swtpm edk2-ovmf dmidecode iptables-nft \
  openbsd-netcat spice-vdagent
aur_install bridge-utils

run sudo systemctl enable --now libvirtd.service
run sudo usermod -aG libvirt,kvm "$USER"
run sudo virsh net-autostart default || warn 'не удалось включить автозапуск сети libvirt default'
run sudo virsh net-start default || true   # уже запущена — не ошибка

# ─────────────────────────────────────────────
# 9. AUR
# ─────────────────────────────────────────────
aur_install \
  quickshell-git gpu-screen-recorder libcava \
  vscodium-bin \
  ttf-material-symbols-variable-git ttf-rubik-vf qt6-m3shapes-git \
  virtio-win libguestfs guestfs-tools \
  caelestia-cli \
  marktext-bin karing-bin teamspeak uxplay modrinth-app-bin

# Зависимости для karing-bin
$PAC libayatana-indicator
# Зависимости для UxPlay
$PAC avahi nss-mdns
# Кодеки
$PAC ffmpeg libva-utils gst-libav gst-plugins-good gst-plugins-bad gst-plugins-ugly

# ─────────────────────────────────────────────
# 10. Caelestia shell
# ─────────────────────────────────────────────

echo
echo "Установка caelestia-dots и caelestia-shell"
if [[ $DRY_RUN == 1 ]] || command -v caelestia >/dev/null 2>&1; then
  run caelestia install || warn 'caelestia install завершился с ошибкой — запусти его вручную после перезагрузки'
else
  warn 'caelestia-cli не установился — выполни `caelestia install` вручную, когда пакет будет установлен'
fi

# Службы
run sudo systemctl enable --now avahi-daemon.service
run sudo systemctl enable --now systemd-timesyncd
run sudo systemctl enable fstrim.timer

echo
if ((${#AUR_FAILED[@]})); then
  warn "не установились AUR-пакеты: ${AUR_FAILED[*]} (проверь имена: paru -Si <пакет>)"
fi
if ((GREETD_SKIPPED)); then
  warn 'greetd установлен, но не включён (занят другой экран входа). Переключиться: sudo systemctl enable --force greetd.service'
fi
echo "Готово. Перезагрузись: применятся группы docker/libvirt/kvm, настройки видеодрайвера и появится экран входа ReGreet."

# ─────────────────────────────────────────────
# Где брать темы для ReGreet (GTK4 + libadwaita)
# ─────────────────────────────────────────────
# Тема, иконки и курсор должны стоять СИСТЕМНО (/usr/share/themes, /usr/share/icons),
# а не в ~/.themes, иначе пользователь greeter их не увидит.
# После установки впиши имена в /etc/greetd/regreet.toml (секция [GTK]).
#
# GTK-темы:
#   - https://www.gnome-look.org (раздел GTK3/4 Themes)
#   - Catppuccin GTK:  https://github.com/catppuccin/gtk  (архивирован, есть форки/AUR)
#   - Colloid:         https://github.com/vinceliuice/Colloid-gtk-theme
#   - Orchis:          https://github.com/vinceliuice/Orchis-theme
#   - Tokyo Night:     https://github.com/Fausto-Korpsvart/Tokyonight-GTK-Theme
#   - Gruvbox:         https://github.com/Fausto-Korpsvart/Gruvbox-GTK-Theme
#   - Rosé Pine:       https://github.com/Fausto-Korpsvart/Rose-Pine-GTK-Theme
#   - adw-gtk3:        https://github.com/lassekongo83/adw-gtk3 (уже поставлен)
# Иконки:    Papirus (поставлен), Tela, Colloid-icon-theme
# Курсоры:   Bibata (поставлен), Catppuccin cursors, Rosé Pine cursor
# Обои:      https://wallhaven.cc, https://unsplash.com
#            положи файл как /usr/share/backgrounds/greeter.jpg и перезапусти скрипт
#            или добавь секцию [background] в /etc/greetd/regreet.toml вручную
# Вдохновение и готовые конфиги: https://www.reddit.com/r/unixporn
# Документация ReGreet:          https://github.com/rharish101/ReGreet
#
# Установка темы из GitHub системно (пример для Colloid):
#   git clone https://github.com/vinceliuice/Colloid-gtk-theme && cd Colloid-gtk-theme
#   sudo ./install.sh --dest /usr/share/themes --tweaks black
