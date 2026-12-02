# Фиксы возможных проблем

## 1 Встроенные скриншоты Mandara

**Ошибка:** `screenshot: не удалось снять экран: invalid capture dimensions`

**Решение:** замена на **grim** делает снимок, **slurp** выбирает область, **wl-clipboard** копирует в буфер, **swappy** рисует поверх снимка.

Установка:

```bash
sudo pacman -S grim slurp wl-clipboard swappy
```

**Замена втроенных биндов Mandara:**

```bash
# весь экран в файл
grim ~/Pictures/Screenshots/$(date +%F_%H-%M-%S).png

# выделенная область в файл
grim -g "$(slurp)" ~/Pictures/Screenshots/$(date +%F_%H-%M-%S).png

# выделенная область сразу в буфер обмена
grim -g "$(slurp)" - | wl-copy

# выделить область, нарисовать стрелки и текст, потом сохранить или скопировать
grim -g "$(slurp)" - | swappy -f -

# конкретный монитор (имена смотрите в wlr-randr)
grim -o DP-1 shot.png
```

**Замена биндов в самом конфиге:**

```bash
# весь экран в буфер
bind=NONE,Print,spawn_shell,grim - | wl-copy

# область в буфер
bind=SUPER,Print,spawn_shell,grim -g "$(slurp)" - | wl-copy

# область в swappy (с редактированием)
bind=ALT,Print,spawn_shell,grim -g "$(slurp)" - | swappy -f -

# область в файл
bind=CTRL,Print,spawn_shell,grim -g "$(slurp)" ~/Pictures/Screenshots/$(date +%F_%H-%M-%S).png
```

**Пример замены:**

![](docs/images/mandara_troubleshooting_screenshot.png)

## 2 Отсутствие окна выбора для демонстрации экрана/записи видео через OBS

Установить графический оверлей wlr-chooser:

```bash
paru -S wlr-utils-bin 
```

Создать и записать в файл по пути `~/.config/xdg-desktop-portal/portals.conf`:

```ini
[preferred]
default=gtk
org.freedesktop.impl.portal.ScreenCast=wlr
org.freedesktop.impl.portal.Screenshot=wlr
```

Создать и записать в файл по пути `~/.config/xdg-desktop-portal-wlr/config`:

```ini
[screencast]
chooser_type=simple
chooser_cmd=wlr-chooser
```

Добавить в автозапуск mango:

```conf
exec_once=wlr-overlayd
```

После правки перезагрузить:

```bash
systemctl --user restart xdg-desktop-portal-wlr xdg-desktop-portal
```

Теперь должен появляться оверлей выбора окон и мониторов.

## 3 Не работает Bluetooth

Установить пакеты (если не установлены):

```bash
sudo pacman -S bluez bluez-utils
```

Включите службу:

```bash
sudo systemctl enable --now bluetooth.service
```

Перед началом сопряжения убедитесь, что Bluetooth-адаптер не заблокирован программно или аппаратно. Проверить это можно с помощью утилиты `rfkill`:

```bash
rfkill list bluetooth
```

Если в выводе вы увидите `Soft blocked: yes` или `Hard blocked: yes`, разблокируйте его:

```bash
rfkill unblock bluetooth
```

> *(Для аппаратной блокировки может потребоваться переключатель на корпусе ноутбука или сочетание клавиш Fn)*.

Теперь всё должно заработать. Если не получилось подключиться через графический интерфейс, перезагрузите систему и попробуйте снова. Если не заработает, можно подключиться через терминал ниже.

**Сопряжение и подключение через bluetoothctl**

Запустите интерактивную оболочку `bluetoothctl`:

```bash
bluetoothctl
```

Ваша последовательность действий внутри этой оболочки будет следующей:

1. **Включите питание адаптера (если оно выключено):**

```bash
power on
```

2. **Включите агент сопряжения:**

Это необходимо для обработки PIN-кодов.

```bash
agent on
default-agent
```

3. **Запустите сканирование устройств:**

```bash
scan on
```

Подождите несколько секунд, пока в выводе не появятся MAC-адреса и имена окружающих устройств. Найдите в списке ваше устройство и запомните его MAC-адрес (например, `00:12:34:56:78:90`).

4. **Выполните сопряжение:** 

Замените `MAC_ADDRESS` на адрес вашего устройства.

```bash
pair MAC_ADDRESS
```

В зависимости от устройства может потребоваться ввести PIN-код или просто подтвердить сопряжение.

5. **Доверьте устройству автоматическое переподключение (рекомендуется):**

```bash
trust MAC_ADDRESS
```

6. **Подключитесь к устройству:**

```bash
connect MAC_ADDRESS
```

После успешного подключения вы увидите сообщение `Connection successful`. Теперь можно выйти из `bluetoothctl` командой `quit`.
