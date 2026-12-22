# Переключатель экранов

Маленькая программа для ноутбука с телевизором или монитором. Если картинка пропала, через 15 секунд она сама возвращает всё как было.

> [!NOTE]
> Первая версия. Версия для Windows проверена только в Wine с одним экраном, версия для macOS собрана, но ещё не запускалась. Если что-то не работает, [напишите](https://github.com/sasiskax41/nitro-v15-rtx4050-hackintosh/issues/new).

## Windows 10 и 11

**[Скачать ScreenSwitcher.exe](https://github.com/sasiskax41/nitro-v15-rtx4050-hackintosh/raw/main/screen-switcher/windows/ScreenSwitcher.exe)**, установка не нужна.

| Кнопка | Клавиши |
|:---|:---|
| Только ноутбук | Ctrl+Alt+1 |
| Только телек | Ctrl+Alt+2 |
| Оба экрана | Ctrl+Alt+3 |
| Одинаково | Ctrl+Alt+4 |

Для каждого экрана можно выбрать разрешение, кнопка «Родное» ставит лучшее для него. Крестик прячет программу к часам, закрыть совсем: правая кнопка по значку → «Выход».

Если Windows покажет «Windows защитила ваш компьютер», нажмите «Подробнее» → «Выполнить в любом случае»: у программы нет платной подписи.

## macOS 13 и новее (Intel и хакинтош)

**[Скачать ScreenSwitcher-mac.zip](https://github.com/sasiskax41/nitro-v15-rtx4050-hackintosh/raw/main/screen-switcher/mac/ScreenSwitcher-mac.zip)**

1. Распакуйте архив в macOS и перетащите ScreenSwitcher в «Программы».
2. Выполните в «Терминале»:

   ```bash
   xattr -dr com.apple.quarantine /Applications/ScreenSwitcher.app
   open /Applications/ScreenSwitcher.app
   ```

   Первая команда снимает блокировку: у программы нет подписи Apple.

Значок появится в строке меню. Там можно выбрать разрешение, а при двух экранах ещё и режим «Оба экрана» или «Одинаково». Выключить один из экранов программа в macOS не может.

**С PrimeBridge:** если работает только экран ноутбука, оставьте его родное разрешение. Другие не проверялись.

## Сборка

`windows/build.sh` (нужен `mono-mcs`) и `mac/build.sh` (на маке, нужны Command Line Tools).
