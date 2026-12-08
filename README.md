# DotBox

Головоломка-пентамино в физическом «боксе»: 12 деталей из спаянных акриловых
шаров, доска 5 × 11 с 55 лунками, полностью процедурная 3D-сцена на RealityKit
(ни одного импортированного меша, текстуры или звукового файла).

## Скачать сборку

Последний собранный `.ipa` лежит в релизах:

**[github.com/sluvskii/DotBox/releases/latest](https://github.com/sluvskii/DotBox/releases/latest)**

Прямая ссылка на файл:

```
https://github.com/sluvskii/DotBox/releases/latest/download/DotBox-unsigned.ipa
```

Сборка **не подписана** — её нельзя просто перетащить на устройство. Варианты
установки: Sideloadly, AltStore или `ios-deploy` с собственным профилем
разработчика. Требуется iOS 18 или новее, только iPhone, портретная ориентация.

К каждому релизу прикладывается `DotBox-screenshots.zip` — снимки экрана,
сделанные UI-тестами на симуляторе.

## Что внутри

| Слой | Путь | Содержимое |
|---|---|---|
| Движок | `Sources/Engine` | Каталог деталей, ориентации, точное покрытие (exact cover) с MRV-эвристикой, генератор уровней, подсказки, состояние партии. Чистый Swift, без UI. |
| Рендер | `Sources/App/Rendering` | Геометрия доски, процедурные меши (доска одним куском с лунками, шары, перемычки, кольца, диски), материалы, процедурная HDRI-среда, камера-риг, контроллер сцены с пружинной физикой «детали в руке». |
| Звук и отдача | `Sources/App/Audio` | Шесть синтезируемых на лету звуков (AVAudioEngine) и паттерны CoreHaptics. |
| Интерфейс | `Sources/App/UI` | SwiftUI-слой поверх `RealityView`: HUD, лоток деталей, плавающие кнопки, настройки, карточка победы. |
| Тесты | `Tests` | Юнит-тесты движка (включая бенчмарк решателя) и UI-тесты, снимающие скриншоты. |

## Сборка локально

Проект генерируется XcodeGen — `.xcodeproj` в репозитории не хранится.

```sh
brew install xcodegen
xcodegen generate
open DotBox.xcodeproj
```

Иконка приложения тоже процедурная:

```sh
python3 Scripts/generate_app_icon.py Sources/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
```

## CI

`.github/workflows/build-ios.yml` на каждый push в `main` или `arena/**`:

1. выбирает Xcode 16 и генерирует проект;
2. собирает неподписанный Release-`.ipa` и публикует его в GitHub Releases;
3. гоняет юнит- и UI-тесты на симуляторе iPhone;
4. вытаскивает скриншоты из `.xcresult`, коммитит их в `ci-artifacts/screenshots`
   и прикладывает к релизу;
5. выводит ошибки компиляции и тестов аннотацией к job'у
   (`Scripts/report_diagnostics.py`).
