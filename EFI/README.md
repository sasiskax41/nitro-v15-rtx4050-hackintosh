# Что лежит в этой папке

[← Назад](../README.md)

Папка EFI для Acer Nitro V15 (ANV15-41, Ryzen 5 7535HS, RTX 4050 Laptop). SMBIOS: `MacBookPro16,1`.

> [!IMPORTANT]
> Серийные номера заменены заглушками. Перед использованием [впишите свои](#1-впишите-свои-серийные-номера).

## Два конфига

| Файл | Для чего |
|:---|:---|
| `OC/config.plist` | Основной: Wi-Fi и Bluetooth, без драйвера NVIDIA. Начинайте с него |
| `OC/config-rtx.plist` | То же самое плюс настройки для RTX 4050: `AMFIPass.kext`, параметры NVIDIA в `boot-args` и `csr-active-config` = `430A0000` |

OpenCore читает только файл с именем `config.plist`. Второй сам не включится.

## Как использовать

### 1. Впишите свои серийные номера

1. Скачайте [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) и создайте номера для `MacBookPro16,1`.
2. Откройте `config.plist` в [ProperTree](https://github.com/corpnewt/ProperTree), раздел `PlatformInfo` → `Generic`.
3. Замените значения:

| Поле | Что вписать |
|:---|:---|
| `SystemSerialNumber` | Serial |
| `MLB` | Board Serial |
| `SystemUUID` | SmUUID |
| `ROM` | MAC-адрес сетевой карты без двоеточий |

То же самое сделайте в `config-rtx.plist`, если он нужен. С заглушками iMessage и FaceTime работать не будут.

### 2. Скопируйте на флешку

Положите папку `EFI` целиком в корень раздела EFI флешки (FAT32). Включите ноутбук, нажмите **F12** и выберите флешку. На внутренний диск переносите только после того, как с флешки всё запустилось.

### 3. Включите RTX 4050 (по желанию)

1. Сделайте запасную загрузку по [шагу 1 инструкции](../INSTALL.md#шаг-1-запасная-загрузка).
2. Переименуйте `config.plist` в `config-base.plist`, а `config-rtx.plist` в `config.plist`.
3. Сверьтесь с [шагом 3](../INSTALL.md#шаг-3-настройки-opencore). Блокировки `com.apple.iokit.IONDRVSupport` в `config-rtx.plist` **нет**, её нужно добавить в `Kernel` → `Block`.
4. Поставьте драйвер и PrimeBridge по шагам 4 и 5.

## Папки

| Папка | Что внутри |
|:---|:---|
| `BOOT` | Файл, с которого начинается загрузка |
| `OC/ACPI` | Таблицы для контроллера ноутбука и питания |
| `OC/Drivers` | Драйверы самого OpenCore |
| `OC/Kexts` | Драйверы для macOS |
| `OC/Tools` | Утилиты в меню загрузки |

## Кексты

| Кекст | Версия | Зачем |
|:---|:---|:---|
| Lilu | 1.7.2 | Основа для других кекстов |
| VirtualSMC, SMCBatteryManager | 1.3.8 | Эмуляция чипа Mac, заряд батареи |
| ECEnabler | 1.0.6 | Помогает читать данные батареи |
| AppleALC | 1.9.8 | Звук (`alcid=11`) |
| VoodooPS2Controller | 2.3.7 | Клавиатура |
| VoodooI2C, VoodooI2CHID | 2.9.1 | Тачпад |
| BrightnessKeys | 1.0.3 | Клавиши яркости |
| RealtekRTL8111 | 2.4.2 | Сеть по кабелю |
| AirportMtkWlan | 2.4.7 | Wi-Fi MediaTek |
| AirportMtkBtFw, AirportMtkBtPatcher | 2.4.7 | Bluetooth MediaTek |
| USBToolBox, UTBMap | 1.2.0 | Карта USB-портов именно этого ноутбука |
| XhciNudge | 1.0.0 | Исправление для USB-контроллера |
| AMFIPass | 1.4.1 | Нужен драйверу NVIDIA, подключён только в `config-rtx.plist` |
| AMDRadeonRembrandtHook | 0.1.2 | Выключен в обоих конфигах |

Кексты и OpenCore принадлежат их авторам, у каждого своя лицензия.
