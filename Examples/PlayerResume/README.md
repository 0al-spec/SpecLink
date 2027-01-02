# С какой секунды продолжится видео?

**42 → 0 → 42 с.** Плеер принял команду продолжить с 42 с, показал начало
видео и только потом вернулся к 42 с. Первый кадр нарушил [правило 0052][52].

| | [Current.swift · работает сегодня](Current.swift) | [Target.swift · проект API](Target.swift) |
|---|---|---|
| Вызов из приложения | `try player.resume()` | `try player.resume()` |
| Что вернётся сразу | Готовый отчёт `PlaybackReport` | `ResumeAttempt` для связи с будущим отчётом |
| Как задать поведение | Выбрать режим локальной модели `Player` | Написать правило выбора позиции и передать зависимости для истории и воспроизведения |
| Откуда берётся первый кадр | Модель возвращает заданную последовательность наблюдений | Приложение подключает наблюдателя к реально показанным кадрам |

**Сегодня** перезапуск можно воспроизвести через публичный API `Admission`.

```swift
let player = Player(apiMS: 42_000, mode: .regression)
let report = try player.resume()
```

[Сгенерированный `Resume`][command] уже использует `@SpecObject(ResumePosition.perform)`
и вызывает [адаптер `VideoDevice`][device] через `try deps.device.perform(request)`.

**В целевом API** автор сам пишет тело действия с двумя зависимостями.

```swift
let start = deps.history.startMS(for: video)
return try deps.playback.play(video.media, atMS: start)
```

По замыслу генератор свяжет зависимости и создаст тесты. Автор заранее
задаст ожидаемое видео и позицию, приложение предоставит `MarkedClipScene`.

**Вариант для обсуждения.** После вызова тест отдельно ждёт отчёт сцены
`let report = try await scene.report(for: attempt)`. Когда закрывать окно
наблюдения, пока не решили. Если к закрытию первый кадр не зафиксирован,
результат останется `unknown`. [SwiftPM](Package.swift) исключает
`Target.swift` из сборки.

## Пять вызовов Current

В таблице время дано в секундах, в программе — в миллисекундах.
Все пять вызовов получают `sent(true)`. `transfer` сравнивает решение
с аргументом `play`, а `verdict` — первый кадр с заранее заданной целью.

| Случай | Ожидание | Решение | Вход `play` | Первый кадр | Позже | `transfer` | `verdict` |
|---|---:|---:|---:|---:|---:|---|---|
| `normal` | 42 | 42 | 42 | 42 | — | `aligned` | `met` |
| `restart` | 42 | 42 | 42 | 0 | 42 | `aligned` | `violated` |
| `known-zero` | 0 | 0 | 0 | 0 | — | `aligned` | `met` |
| `recovery-17` | 42 | 42 | 0 | 42 | — | `changed` | `met` |
| `lost` | 42 | 42 | 42 | неизвестно | 42 | `aligned` | `unknown` |

Если плеер помнит позицию этого видео в текущей сессии, она имеет
приоритет перед API. Ноль тоже известная позиция. При отсутствии такой
записи действует позиция API. Допуск для первого кадра того же видео
составляет ±500 мс включительно.

В `recovery-17` API вернул 17 с, в `play` пришёл ноль, а плеер восстановил
42 с из истории. В `lost` поздний кадр не заполняет пробел в наблюдениях.
Подтверждённое отключение функции даёт отдельный результат `unavailable`.

## Запуск

Из корня репозитория запустите пример со Swift 6.4. На Mac нужна macOS 15+.

```sh
swift run --package-path Examples/PlayerResume Current
```

[Проверка для CI](../../Tools/check-player-example.py) сверяет вывод `Current`
и результаты тестов. Для `Target.swift` она проверяет синтаксис и исключение
из сборки. Нужен Python 3.9+. Используйте разные каталоги `scratch` и `cache`
вне репозитория. Если пути не заданы, команды создадут временные каталоги.

```sh
scratch="${scratch:-$(mktemp -d)}"
cache="${cache:-$(mktemp -d)}"
python3 -B Tools/check-player-example.py --scratch-path "$scratch" --cache-path "$cache"
```

## Что пишет автор

- **Контракт.** Автор связывает [критерий 0052][52], [паспорт][passport],
  [профиль][contracts] и [карту сценариев](scenarios.json).
- **Приложение.** Автор реализует [адаптер `VideoDevice`][device], задаёт
  правило расчёта цели и источник наблюдений. [Генератор][generator] по
  контракту создаёт `Player.resume()` и команду `Resume`. Макрос `@SpecObject`
  добавляет зависимости и регистрирует вход. [Локальная модель][model]
  имитирует показ кадров. Для [прогона с Metal][metal] нужен отдельный
  наблюдатель приложения и размеченный клип.
- **Тест.** Автор задаёт входы и ожидаемые значения в [таблице M13][table]
  до запуска, независимо от кода плеера и журнала. В [тестах публичного API][reviewed]
  он вручную сопоставляет случаи с `PlaybackMode` и выбирает ключ для `@Test`.

**Накладные расходы.** Для [выбора профиля][bindings] достаточно двух полей
`profile` и `passportDigest`. Вместе с контрактом их [стало 20 вместо 27][cost].
Автор по-прежнему сверяет версии, обновляет хеши и поддерживает адаптер.
Время внедрения и задержку вызова здесь не измеряли.

## Что дают M11–M13

| Этап | Что можно проверить |
|---|---|
| [M11 · Semantic Diff][57] | [Разбор перезапуска][m11] показывает, что замена «первого кадра» на «любой подходящий» скрыла бы ошибку на той же записи. Менять ли требование, решает владелец. |
| [M12 · Привязки Swift][58] | Через [`SwiftProofNode`][typed] тесты находят в закреплённой версии 0052 критерий, сценарий и конкретный шаг. |
| [M13 · Генерация тестов][59] | [Отдельный генератор][m13] создаёт тесты Swift Testing по таблице и привязкам. Тесты проверяют модель с заданным порядком кадров. Одного текста требования для генерации недостаточно. |

[ReviewedResumeTests.swift][reviewed] вызывает публичный `Player.resume()`
для 10 из 11 примеров M13. В `restart` тест сверяет цель, аргумент, кадры
и вердикт. Четыре граничных случая проверяют числа. Для `reversed` нужна
последовательность позиций 42 → 0 с. Режим `.reversed` в `Admission` меняет
порядок наблюдений, поэтому этот пример остаётся в отдельной модели M13.

<details>
<summary>Как проверить сценарий и обновить привязки</summary>

### Как распознать сценарий

[Тест](Tests/PlayerResumeTests/PlayerResumeTests.swift) отмечен привязкой

```swift
@Test(.verifies(ResumePosition.scenarios.regression))
```

[Плагин SwiftPM][plugin] создаёт ключи всех 12 сценариев в тестовом модуле.
[Генератор][projection] читает ID, заголовок и шаги из
`specification.bdd_scenarios`. Автор [карты](scenarios.json) указывает
связи с критериями паспорта и случаями [плана][pilot].

| Что ищем | Адрес |
|---|---|
| Обязательство о позиции первого кадра | `player.resume.preserves-position` → `/acceptance/0` |
| Проверка регрессии между сборками | `SPECLINK-RESUME-0052-REGRESSION` → `/acceptance/1` |
| Случаи из плана | `reference`, `regression`, `wrong-video` |

Через `Test.current` тест читает свою привязку и сверяет критерий
и SHA-256 паспорта с отчётом плеера. В плане `new-session` совпадает
с `reference` по входам, но проверяет границу сессии. По числу 42
выбрать наблюдение нельзя. Для двух сборок есть [план прогона][runs]
и [привязка наблюдений][history]. Наличие ключа не подтверждает
выполнение всех шагов или приёмку релиза.

### После изменения правила

В [SpecScenarios.json](SpecScenarios.json) `outcome.command` должен
совпадать с [контрактом профиля][contracts]. В режиме `forwarded`
плагин создаёт `Resume` из [общего шаблона][command]. Генератор
сценариев сверяет команду, метод `VideoDevice.perform`, узел,
паспорт, план, карту, вызов `Player.resume` и наблюдателя `present`.
Посмотреть привязки без запуска плеера можно из корня репозитория.

```sh
swift run --package-path Developer spec-scenarios --explain Examples/PlayerResume/SpecScenarios.json
```

При изменении узла, паспорта или плана сверьте случаи с
[таблицей в proposal 0012][proposal]. Обновите связи и SHA-256 в карте,
затем `outcome.mapDigest` и хеши изменившихся входов в `SpecScenarios.json`.
Ключи пересоберёт плагин. При изменении конфигурации заново сверьте
[таблицу M13][table] и её хеш в [тестах][reviewed] и [проверке M13][pin].
Подключение другого `@SpecObject` показано [на примере Lane][lane].

</details>

На каждом milestone и при изменении публичного API, привязок или сценариев
[сверяйте обе версии](../../.agents/skills/speclink-player-example/SKILL.md)
с тестами и README. Даже если правки не нужны, укажите в PR вывод и результаты
прогонов. Отметьте, что не удалось проверить. Меняйте `Target.swift` только
при пересмотре [архитектурного замысла][intent].

[52]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[57]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0057.yaml
[58]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0058.yaml
[59]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0059.yaml
[passport]: ../../Experiments/PlayerResume/passport.json
[contracts]: ../../Experiments/OutcomeGeneration/contracts.json
[bindings]: ../../Experiments/OutcomeGeneration/bindings.json
[cost]: ../../.specgraph-workspace/docs/reviews/derive-adapters.md
[device]: ../../Experiments/OutcomeGeneration/Sources/Demo/Video.swift
[generator]: ../../Experiments/OutcomeGeneration/Sources/OutcomeGenerator/emit.swift
[model]: ../../Experiments/OutcomeGeneration/Sources/Demo/VideoObservations.swift
[metal]: ../../Experiments/OutcomeGeneration/README.md#check-live-playback
[table]: ../../Experiments/GeneratedPlayerTests/review.json
[pin]: ../../Experiments/GeneratedPlayerTests/check.py
[reviewed]: Tests/PlayerResumeTests/ReviewedResumeTests.swift
[m11]: ../../.specgraph-workspace/docs/reviews/m11-semantic-diff.md
[typed]: ../../Sources/SwiftProofBindings/Addresses.swift
[m13]: ../../Experiments/GeneratedPlayerTests/README.md
[plugin]: ../../Plugins/GenerateSpecScenarios/plugin.swift
[projection]: ../../Sources/ScenarioProjection/Projection.swift
[pilot]: ../../Experiments/PlayerResume/pilot.py
[runs]: ../../Experiments/PlayerResume/README.md
[history]: ../../Experiments/OutcomeHistory/README.md#bdd-scenarios
[command]: ../../Sources/OutcomeCommand/OutcomeCommand.swift
[proposal]: ../../.specgraph-workspace/docs/proposals/0012-player-resume.md
[lane]: ../../Developer/README.md#generate-test-keys-for-a-specobject
[intent]: ../../.specgraph-workspace/docs/proposals/0010-executable-intent.md
