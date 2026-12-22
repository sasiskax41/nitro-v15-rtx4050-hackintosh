# RTX 4050 в macOS на Acer Nitro V15

Как заставить GeForce RTX 4050 Laptop работать в macOS 26 на Acer Nitro V15 (AMD + NVIDIA) и выводить картинку на встроенный экран.

Это заметки с одного реального ноутбука, а не готовая сборка. Своих драйверов здесь нет, только порядок действий и ссылки на авторов.

> [!WARNING]
> Всё на свой страх и риск. Ошибка в EFI может оставить macOS без загрузки, поэтому сначала сделайте запасную загрузку (шаг 1).

## На чём проверено

| | |
|:---|:---|
| Ноутбук | Acer Nitro V15 |
| Видеокарта | GeForce RTX 4050 Laptop, 6 ГБ (`10de:28a1`) |
| Встроенная графика | Radeon 660M (`1002:1681`) |
| macOS | 26.6.2 |
| Загрузчик | OpenCore |
| Драйвер NVIDIA | [NullMoth](https://github.com/nullmoth/nvidia-macos-driver) 2.8.1 |
| Вывод на экран ноутбука | [PrimeBridge](https://github.com/myvoow/PrimeBridge) 0.7.1 |

## Что работает

| | |
|:---|:---|
| RTX 4050 с Metal | ✅ |
| Экран ноутбука, 1920×1080, 60 Гц | ✅ если HDMI не подключён |
| Телевизор по HDMI | ⚠️ главным становится телевизор, ноутбук показывает его копию, иногда не на весь экран |
| Radeon 660M в macOS | ❌ не используется: картинку рисует RTX |

## Установка

### 1. Запасная загрузка

1. Скопируйте папку EFI и `config.plist` в надёжное место.
2. На другом диске или флешке сделайте вторую копию EFI и добавьте в её `boot-args` параметр `-nvoff`. Он отключает драйвер NVIDIA.
3. Загрузитесь с этой копии и убедитесь, что macOS запускается. Без этого дальше не идите.

### 2. Command Line Tools

```bash
xcode-select --install
```

### 3. NullMoth

Установите версию 2.8.1 по [инструкции её авторов](https://github.com/nullmoth/nvidia-macos-driver/blob/v2.8.1/README.md). Для установки нужно ослабить защиту macOS (SIP и AMFI), это снижает безопасность системы.

После перезагрузки в «Об этом Mac» → «Отчёт о системе» → «Графика» должна появиться GeForce RTX 4050 с поддержкой Metal.

### 4. PrimeBridge

Экран ноутбука подключён к Radeon, а для неё в macOS нет драйвера. PrimeBridge передаёт на него картинку с RTX.

В OpenCore параметр `Misc > Security > Vault` должен быть `Optional`.

```bash
git clone https://github.com/myvoow/PrimeBridge.git
cd PrimeBridge
./install.sh --dry-run
```

Пробный запуск ничего не меняет. Если ошибок нет:

```bash
./install.sh
```

Команда ставит текущую версию PrimeBridge. Здесь проверена 0.7.1.

Отключите HDMI, перезагрузитесь и проверьте результат:

```bash
./doctor.sh
```

Подробности: [инструкция PrimeBridge](https://github.com/myvoow/PrimeBridge/blob/HEAD/docs/install.md).

## Если что-то пошло не так

| Проблема | Что делать |
|:---|:---|
| Чёрный экран | Загрузитесь с запасной копии с `-nvoff` и верните старый `config.plist` |
| Нужно убрать PrimeBridge | `./uninstall.sh` в его папке |
| Интерфейс тормозит | Поставьте обычные обои вместо живых, включите «Уменьшить прозрачность» и «Уменьшить движение». Здесь нагрузка WindowServer упала со 110–180% до 12% |
| Мыло на телевизоре | Выберите его родное разрешение |

Отключите автообновление macOS: на других версиях эта связка не проверялась.

## Не выкладывайте свой config.plist

В разделе `PlatformInfo` лежат серийные номера. Перед публикацией удалите `SystemSerialNumber`, `MLB`, `SystemUUID` и `ROM`. По этой же причине здесь нет готовой папки EFI.

## Благодарности

- [NullMoth Systems](https://nullmothsystems.com): драйвер NVIDIA для macOS.
- [myvoow](https://github.com/myvoow/PrimeBridge): PrimeBridge.

Проект не связан с NullMoth Systems, PrimeBridge, Acer, NVIDIA и Apple. У программ по ссылкам свои лицензии.
