# С какой секунды продолжится видео?

У зрителя сохранена позиция 42 с. Он нажимает «Продолжить». Плеер
принимает команду `play(42)` и первым показывает кадр с отметкой 0 с.
**Плеер ответил успешно. Зритель видит начало видео.**

- [Current.swift](Current.swift) запускает два случая через публичный API
  эксперимента. Обоим достаточно обычного вызова `try player.resume()`.
- [Target.swift](Target.swift) показывает целевой код автора правила и теста.
  Это проект API. SwiftPM исключает этот файл из сборки.
- [PlayerResumeTests.swift](Tests/PlayerResumeTests/PlayerResumeTests.swift)
  проверяет доступное сегодня поведение, включая случаи на границе допуска.

## Запуск

На macOS 15 или новее со Swift 6.4 из корня репозитория выполните

```sh
swift run --package-path Examples/PlayerResume Current
swift test --package-path Examples/PlayerResume
```

В обоих случаях ниже вход в `play` совпадает с решением. Сравнить их
по одному ответу `sent(true)` невозможно.

| Случай | Решение | Вход в play | Первый кадр | Следующий кадр | Outcome |
|---|---:|---:|---:|---:|---|
| Обычный запуск | 42 с | 42 с | 42 с | — | `met` |
| Сбой старта | 42 с | 42 с | 0 с | 42 с | `violated` |

Пример использует локальную модель. В [отдельном прогоне с Metal](../../Experiments/OutcomeGeneration/README.md)
плеер и наблюдатель работают с размеченными кадрами. Данные демонстрации
не подтверждают показ кадра на устройстве зрителя или приёмку релиза.

## Одно правило для обеих версий

[Критерий SPECLINK-SPEC-0052, пункт 0](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml)
требует, чтобы первый показанный кадр относился к тому же видео и отличался
от ожидаемой позиции максимум на 500 мс в любую сторону. Ожидание фиксируется
до команды. Поздний кадр не исправляет первый.

- Если плеер помнит позицию этого видео в текущей сессии, она имеет
  приоритет, даже когда равна нулю.
- При неизвестной позиции, другой сессии или другом видео применяется позиция API.
- Если первый кадр не наблюдался, вывод остаётся `unknown`. Если отключение
  функции подтверждено, результат — `unavailable`.

Есть и обратный случай. При известной позиции 42 с плеер может получить
`play(0)` и восстановить 42 с самостоятельно. Тогда расхождение при передаче
остаётся видимым, а результат для зрителя соответствует критерию.

## Что пишет автор и что делает генератор

| Шаг | Сегодня | Эталон |
|---|---|---|
| Описать обещание | [SpecGraph](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) задаёт критерий и BDD-сценарии. [FeaturePassport](../../Experiments/PlayerResume/passport.json) связывает критерий с кодом и наблюдателем. | Тот же критерий даёт типизированный адрес операции и теста. |
| Реализовать правило | Автор выбирает профиль и хеш паспорта в [bindings.json](../../Experiments/OutcomeGeneration/bindings.json). В [Video.swift](../../Experiments/OutcomeGeneration/Sources/Demo/Video.swift) он реализует адаптер `VideoDevice`. | Автор пишет правило выбора позиции и действие. Зависимости разрешают чтение снимка сессии и вызов плеера. |
| Вызвать | [Плагин](../../Experiments/OutcomeGeneration/Plugins/OutcomeGeneration/plugin.swift) запускает [генератор](../../Experiments/OutcomeGeneration/Sources/OutcomeGenerator/emit.swift). Он создаёт метод `Player.resume()`. Макрос `@SpecObject` добавляет зависимости и регистрирует вход. | Вызов остаётся тем же. Генератор выводит больше связей из каталога и сигнатур. |
| Связать тест | [Общий плагин](../../Plugins/GenerateSpecScenarios/plugin.swift) читает узел и [карту привязок](scenarios.json). Автор выбирает сгенерированный ключ в `@Test`. | Генератор даёт ключи для каждого поддержанного профиля. |
| Проверить | [Проверяющий код](../../Experiments/OutcomeGeneration/Sources/Demo/Support.swift) фиксирует цель, вызывает команду и сверяет [наблюдение](../../Experiments/OutcomeGeneration/Sources/Demo/VideoObservations.swift). | По привязке теста инструменты подключают независимое ожидание и наблюдателя. Реальный источник наблюдений предоставляет приложение. |

## Как распознать сценарий

[Сценарий `SPECLINK-RESUME-0052-REGRESSION`](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml#L90)
описывает сравнение двух сборок. В [плане эксперимента](../../Experiments/PlayerResume/pilot.py)
это несколько случаев, включая `reference` для A и `regression` для B.
Отдельный случай `new-session` совпадает с `reference` по входам, но проверяет
границу сессии. По числу 42 выбрать правильное наблюдение нельзя.

В [тесте](Tests/PlayerResumeTests/PlayerResumeTests.swift) уже работает запись

```swift
@Test(.verifies(ResumePosition.scenarios.regression))
```

При `swift test` [общий генератор](../../Sources/ScenarioProjection/Projection.swift)
создаёт ключи всех 12 сценариев в модуле тестов. Каждому ключу соответствуют
ID, заголовок и шаги из `specification.bdd_scenarios`. Автор [карты](scenarios.json)
указывает, какие случаи из плана и какие критерии паспорта относятся к сценарию.
В [SpecScenarios.json](SpecScenarios.json) указано, что `@SpecObject(ResumePosition.perform)`
принадлежит структуре `Resume`. Для профиля `resume` поле `outcome.command`
должно совпасть с [contracts.json](../../Experiments/OutcomeGeneration/contracts.json).
При `forwarded` плагин создаёт `Resume` из [общего шаблона](../../Sources/OutcomeCommand/OutcomeCommand.swift).
Генератор сценариев проверяет объявление команды из этого шаблона и метод
`VideoDevice.perform` в закреплённом файле `Video.swift`. Затем он сверяет узел,
паспорт, план, карту и привязку к `Player.resume` и наблюдателю `present`.
Из корня репозитория можно увидеть все связи без запуска плеера.

```sh
swift run --package-path Developer spec-scenarios --explain Examples/PlayerResume/SpecScenarios.json
```

| Что ищем в этом тесте | Адрес |
|---|---|
| Обязательство о позиции первого кадра | `player.resume.preserves-position` → `/acceptance/0` |
| Проверка регрессии между сборками | `SPECLINK-RESUME-0052-REGRESSION` → `/acceptance/1` |
| Случаи из плана | `reference`, `regression`, `wrong-video` |

При изменении узла, паспорта или плана сначала сверьте случаи с
[таблицей в proposal 0012](../../.specgraph-workspace/docs/proposals/0012-player-resume.md).
В карте обновите связи и SHA-256 нужных файлов. Проверьте изменения карты,
затем обновите `outcome.mapDigest` и хеши изменившихся входов в `SpecScenarios.json`.
Перестановка двух кодов меняет хеш карты. Swift-файл с ключами пересоберёт
[плагин](../../Plugins/GenerateSpecScenarios/plugin.swift). Как подключить его к другому
`@SpecObject`, показано [на примере Lane](../../Developer/README.md#generate-test-keys-for-a-specobject).

Через `Test.current` тест читает собственную привязку, сверяет критерий и
SHA-256 паспорта с отчётом плеера и проверяет первый кадр. Это локальная
проверка модели. Для сравнения двух сборок есть [план прогона](../../Experiments/PlayerResume/README.md)
и [привязка наблюдений](../../Experiments/OutcomeHistory/README.md#bdd-scenarios).
Узел остаётся `outlined`. Само наличие ключа не подтверждает выполнение
всех шагов. В эталоне ещё предстоит подключить `MarkedClipScene` и
автоматическую передачу зависимостей из правила.

Открывайте оба Swift-файла рядом. При изменении публичного API обновляйте
`Current.swift` вместе с тестами. Меняйте `Target.swift` при пересмотре
[архитектурного замысла](../../.specgraph-workspace/docs/proposals/0010-executable-intent.md).
