# Сборка для iPhone

Рабочий каталог во всех командах — распакованная папка AsphaltHorizon с файлом README.md. Требуется Mac с Xcode 16 или новее. Используйте Bash или Zsh. При наличии нескольких версий Xcode укажите нужную через DEVELOPER_DIR.

## 1. Проверка без подписи

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
xcrun --sdk iphoneos --find metal
xcodebuild -list -project AsphaltHorizon.xcodeproj
bash Tools/build.sh check
```

Команда check собирает Release для generic/platform=iOS с CODE_SIGNING_ALLOWED=NO. Результат появится в `build/DerivedData/Build/Products/Release-iphoneos/AsphaltHorizon.app`. Если xcrun не находит metal, установите компонент Metal Toolchain через Xcode Settings → Components. В версиях Xcode с отдельной загрузкой компонента доступна команда `xcodebuild -downloadComponent MetalToolchain`.

## 2. Подписанный IPA для разработки

В Xcode → Settings → Accounts добавьте Apple Account команды разработчика. В Certificates, Identifiers & Profiles проверьте сертификат Apple Development, App ID и регистрацию UDID тестового телефона. При автоматической подписи Xcode может управлять профилями в рамках прав вашей учётной записи. Параметр -allowProvisioningUpdates разрешает Xcode обращаться к Apple и обновлять профили. Не передавайте никому закрытый ключ и пароль.

Выполните в терминале и введите реальные значения команды и идентификатора. Team ID содержит десять символов. Bundle ID должен принадлежать вашей команде и соответствовать App ID профиля.

```bash
printf 'Apple Team ID > '
read -r TEAM_ID
printf 'Bundle Identifier > '
read -r BUNDLE_ID
export TEAM_ID BUNDLE_ID
bash Tools/build.sh signed
```

Результат ищите в `build/<дата-время>/Export/`. Скрипт создаёт отдельную папку для каждой сборки и печатает путь к IPA. Встроенный шаблон ExportOptions.plist использует способ `debugging` для зарегистрированных устройств. Этот способ доступен в современных версиях Xcode. Если учетная запись Personal Team не разрешает экспорт, запускайте через Xcode → Product → Run. Для TestFlight или App Store потребуется другой способ распространения и подготовка материалов приложения.

### Эквивалентные команды вручную

После ввода TEAM_ID и BUNDLE_ID выше можно выполнить эти команды вместо скрипта signed.

```bash
OUT="$PWD/build/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
cp Tools/ExportOptions.plist "$OUT/ExportOptions.plist"
/usr/bin/plutil -insert teamID -string "$TEAM_ID" "$OUT/ExportOptions.plist"

xcodebuild -project AsphaltHorizon.xcodeproj \
  -scheme AsphaltHorizon \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT/AsphaltHorizon.xcarchive" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  CODE_SIGN_STYLE=Automatic \
  archive

xcodebuild -exportArchive \
  -archivePath "$OUT/AsphaltHorizon.xcarchive" \
  -exportPath "$OUT/Export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -allowProvisioningUpdates
```

### Проверка и установка

На iPhone включите режим разработчика, подключите устройство и подтвердите доверие. Установите подписанный IPA через Xcode → Window → Devices and Simulators → Devices → Installed Apps → «+». Профиль должен разрешать именно этот iPhone. Для установки извлечённого приложения из терминала после ручных команд используйте идентификатор из списка devicectl.

```bash
IPA="$(find "$OUT/Export" -type f -name '*.ipa' -print -quit)"
unzip -tq "$IPA"
ditto -x -k "$IPA" "$OUT/Verify"
APP="$OUT/Verify/Payload/AsphaltHorizon.app"
codesign --verify --deep --strict --verbose=2 "$APP"
xcrun devicectl list devices
printf 'Device identifier > '
read -r DEVICE_ID
xcrun devicectl device install app --device "$DEVICE_ID" "$APP"
```

## 3. Неподписанный IPA

```bash
bash Tools/build.sh unsigned
```

Скрипт собирает приложение для физического устройства без подписи, создаёт структуру `Payload/AsphaltHorizon.app` и упаковывает её командой ditto. Результат — `build/AsphaltHorizon-unsigned.ipa`. Это артефакт для анализа или последующей разрешённой подписи. iOS на обычном устройстве проверяет подпись и профиль. Для установки используйте раздел 2 или Product → Run. Xcode -exportArchive предназначен для поддерживаемых видов распространения с подписью.

## 4. Диагностика

| Сообщение | Что проверить |
| --- | --- |
| Signing requires a development team | TEAM_ID, вход в Accounts, права команды |
| Failed registering bundle identifier | Уникальность BUNDLE_ID и права на него |
| Provisioning profile doesn’t include device | UDID устройства в профиле команды и срок его действия |
| Metal toolchain missing | Выбранный Xcode и компонент Metal Toolchain |
| Нет приложения в архиве | Схема AsphaltHorizon, generic/platform=iOS, SKIP_INSTALL=NO |
| Ошибка загрузки ресурса | Resources в Copy Bundle Resources и Racing.metal в Compile Sources |

Сценарии проверены синтаксически в Linux. Запуск xcodebuild и devicectl в этой среде недоступен.
