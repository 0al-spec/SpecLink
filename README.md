# SpecLink

**[Player.resume() · пять случаев](Examples/PlayerResume/README.md)** · [Рабочий Swift](Examples/PlayerResume/Current.swift) · [Проект API](Examples/PlayerResume/Target.swift) · [Тесты](Examples/PlayerResume/Tests/PlayerResumeTests/)

SpecLink связывает Swift-объект, его тесты и наблюдение о вызове с конкретным сценарием SpecGraph и критерием FeaturePassport. В примере два маршрута проходимы, но первая дорога закрыта. Объект получает доступ к чтению состояния дорог и выбирает второй маршрут.

```swift
@SpecObject(RouteSpec.selection)
public struct RouteSelector: Sendable {
    public func callAsFunction(_ candidates: [Candidate]) -> Route? {
        let available = PredicateSpec<Candidate> {
            $0.isPassable && deps.roads.isOpen($0.route)
        }
        return candidates.first(where: available.isSatisfiedBy)?.route
    }
}
```

[Сценарий](Examples/Route/Workspace/specs/nodes/DEMO-SPEC-0001.yaml) запрашивает `roads.read`. [Swift mapping](Examples/Route/mapping.json) сопоставляет этому доступу свойство `roads` и протокол `RoadReading`. [Паспорт](Examples/Route/passport.json) связывает элемент реализации и критерий с ревизией сценария и точкой наблюдения. При отсутствии `requires` объект получает пустой набор зависимостей. Протоколы ограничивают доступ через `deps`. Прямое обращение к глобальным API по-прежнему возможно.

Для [нативного BDD SpecGraph](.specgraph-workspace/docs/reviews/0007-core-mvp/core-4.md) команды `generate-native` и `verify-native` читают список возможностей из отдельного файла. В этом режиме `requires` внутри сценария считается ошибкой. Сам SpecGraph проверяет исходный YAML.

[Эксперимент с экспортом для ревью](Experiments/SymbolBindings/README.md) сопоставляет привязку Swift-символа к критерию, полученное значение и результат операции. Для проверки нужны сохранённые данные сборки.

[История наблюдений](Experiments/OutcomeHistory/README.md) сопоставляет две сборки одного эксперимента и повторную активацию после отката. В отчёте остаются и обязательства из FeaturePassport без наблюдений.

## SwiftProof M11–M13 · Почему тест пропустил перезапуск?

Продуктовое правило находится в [Player](https://github.com/0al-spec/Player) по адресу `PLAYER-SPEC-0001#/acceptance/0`. В SpecLink [текущий узел 0052](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) описывает контракт SDK. Примеры с плеером в M11–M15 проверяют SpecLink на [закреплённом снимке 0052](Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml). Их результаты относятся к этому снимку.

**42 → 0 → 42 секунды.** В `play` передали 42, первый кадр показал начало видео, затем плеер вернулся к 42. Проверка аргумента прошла. Правило из снимка нарушено уже на первом кадре.

| Узел | Что проверить | Запуск и результаты |
| --- | --- | --- |
| [M11 · Semantic Diff](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0057.yaml) | Если засчитывать любой подходящий кадр, тот же перезапуск пройдёт проверку. А какую позицию выбрать, когда плеер помнит ноль, а API вернул 42? | [ResumePriority](Experiments/ResumePriority/README.md) · [Отчёт](.specgraph-workspace/docs/reviews/m11-semantic-diff.md) |
| [M12 · Привязки Swift](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0058.yaml) | На этикетке `EXPRESS`, хотя рендерер получил `standard`. Где подменили выбранный сервис? | [ParcelProof](Examples/ParcelProof/README.md) · [Отчёт](.specgraph-workspace/docs/reviews/m12-parcel-proof.md) |
| [M13 · Swift Testing](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0059.yaml) | Сгенерированный тест `restart` ловит реализацию, которая принимает исправление на втором кадре. При обратном порядке кадров старт верный. | [GeneratedPlayerTests](Experiments/GeneratedPlayerTests/README.md) · [Отчёт](.specgraph-workspace/docs/reviews/m13-generated-player-tests.md) |

M13 использует `SwiftProofBindings` из M12 для точной ссылки на критерий и шаг сценария в закреплённой версии 0052. Для примера из M11 автор заранее задаёт ожидаемый результат в [таблице тестов](Experiments/GeneratedPlayerTests/review.json). Журнал воспроизведения не участвует в расчёте ожиданий. Все три проверки локальные. M13 работает с моделью плеера.

## Карта SpecLink в SpecSpace

[План SwiftProof M11–M16](.specgraph-workspace/docs/proposals/0017-swiftproof-roadmap.md) принят. [В SpecSpace](Tools/README-roadmap.md) видны все шесть канонических узлов. 2 января 2027 года владелец принял [локальный результат M14](Experiments/DeliveryLevels/README.md#milestone-handoff). В отдельном [пилоте M15](Experiments/DeliveryLevels/Lenses.md) семь линз позволяют сопоставить тест аргумента, доставку сборки и первый кадр для одного критерия. M16 остаётся в плане.

[Канонический граф](.specgraph-workspace/specs/nodes/) начинается с [SPECLINK-SPEC-0016](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0016.yaml). Каждый YAML-узел задаёт текущие `status` и `gate_state`, связи, критерии и сценарии. [При принятии структуры](.specgraph-workspace/docs/reviews/roadmap-adoption.md) из 43 узлов 42 получили статус `outlined`, а [0025 · M1](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0025.yaml) — `specified`.

На [карте](.specgraph-workspace/docs/roadmap.md) откройте 0016 → 0036 → 0024. Отсюда доступны M1 через 0025 и M2 через 0038 → 0026. [Оба узла прошли ревью](.specgraph-workspace/docs/reviews/m1-m2-lifecycle.md) и имеют `status: reviewed` и `gate_state: none`. Зависимость M2 от M1 задаёт порядок работы. [Локальный просмотр](.specgraph-workspace/docs/roadmap.md#local-preview) по умолчанию открывает копию канонического графа. Для прежних черновиков и исторических счётчиков Core используйте [режим `--draft`](.specgraph-workspace/docs/roadmap.md#historical-draft-preview).

## От сценария Route до проверки результата

1. **Найдите привязку.** В FeaturePassport `selection-binding` связывает сценарий `DEMO-ROUTE-001` и критерий `deterministic-selection`. Из сценария, паспорта и mapping [генератор собирает каталог](#генерация-и-проверка). Плагин SwiftPM читает его при сборке.
2. **[Запустите M1](Examples/MacroTrial/README.md).** Пример сам готовит каталог для каждого варианта. В [объекте](Examples/MacroTrial/Object.swift) `@SpecObject` указывает на `RouteSpec.selection`, а в [Swift Testing](Examples/MacroTrial/Tests/RouteTests/Selection.swift) `@Test(.verifies(RouteSpec.firstAvailable))` связывает тест с обязательством. С фильтром `closedRoad` привязка остаётся без результата, а отдельный запуск приложения по-прежнему регистрирует вход в объект.
3. **Проверьте передачу решения.** Чтобы узнать, получила ли функция выбранный маршрут, [сопоставьте решение, фактический аргумент и ответ](#что-получил-потребитель) в одной операции. Для этого нужны отдельные наблюдения. В локальном отчёте допуск свидетельств остаётся `not_evaluated`.

### M2 в Host

[Узел 0026](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml) задаёт три критерия выбора маршрута на одном снимке дорог. Его `acceptance_evidence` описывает [одобренный пилот на ревизии `3f9f3aa`](.specgraph-workspace/docs/reviews/m2-route-contracts.md). Для новых запусков в [Host](Host/Package.swift) у `CheckedRouteSelector` есть собственный [черновик FeaturePassport](Examples/RouteContracts/passport.json) — `fp.speclink.route.contracts`. [Mapping](Examples/RouteContracts/mapping.json) связывает критерии с семью BDD-сценариями. Прежний паспорт Route по-прежнему даёт [`site.anchor mismatch`](Tools/check-contract-index.sh) даже при том же site 17.

В режиме `specgraph_trial` поле `locator.review_state` паспорта должно точно совпадать со `status` узла. Допустимы `specified`, `linked` и `reviewed` при `gate_state: none`. Поля `spec_sha256` и `mapping_sha256` фиксируют SHA-256 байтов YAML и mapping соответственно. [Каталог M2](Examples/RouteContracts/Catalog.json) привязан к версии 0026 со статусом `reviewed`. Паспорт остаётся черновиком, режим trial не создаёт `reviewedContract`, а допуск свидетельств остаётся `not_evaluated`.

В [`CheckedRouteSelector`](Sources/RouteContracts/RouteContracts.swift) укажите `contract: RouteRules.self` в `@SpecObject`. Объявите для синхронного `callAsFunction` тип возврата `Result<RouteChoice, RouteViolation>`. В самом теле возвращайте `.selected(candidate.route)` или `.noPath`. [Макрос](Sources/SpecLinkMacros/SpecLinkMacros.swift) проверяет `requires` до вызова тела и `ensures` после него. Он сам оборачивает выбор в `.success` или возвращает `.failure` при нарушении правила SpecificationCore.

В [тестах](Tests/RouteContractTests/RouteContractTests.swift) сравните три исхода. Правило проверяет только дороги кандидатов из запроса. Если состояние хотя бы одной из них неизвестно, тело не запускается. Вход при этом регистрируется только при активной операции с подключённым sink. Вызов возвращает `.failure(.preconditionFailed(.knownRoads))`. Если всё известно и подходящих кандидатов нет, корректный ответ — `.success(.noPath)`. Если тело пропустило первый подходящий маршрут, вызывающий код получит `.failure(.postconditionFailed(.firstAvailable))` вместо маршрута.

После [подготовки зависимостей](#запуск-инструментов-разработки) запустите `sh Tools/check.sh --expect-fixture full`. Сравните с `sh Tools/check.sh --expect-fixture filtered --filter picksFirstAvailable`. Откройте `contracts.json` в каталоге каждой попытки `.evidence/run.*`. В `criteria` видны итоги, в `findings` — семь тестовых обязательств, в `compiler` — результаты [`swiftc -typecheck`](Tools/check-contract-bindings.sh).

| Критерий 0026 | Полный прогон | Фильтр без тестов M2 |
| --- | --- | --- |
| `/acceptance/0` · `known-request` | `passed` | `no_result` |
| `/acceptance/1` · `eligible-result` | `passed` | `no_result` |
| `/acceptance/2` · `required-bindings` | `passed` | `passed` |

Третий критерий проверяется независимо от тестов. Полный набор правил должен дать `typechecked`, а удаление по очереди `requires` и `ensures` — `unbound_rule_rejected`. Отчёт остаётся `provider_reported` с admission `not_evaluated`. Он не показывает, какой аргумент получил следующий потребитель.

Для отдельной сверки [соберите `spec-catalog`](#генерация-и-проверка) и выполните `"$bin/spec-catalog" verify-trial .specgraph-workspace Examples/RouteContracts/passport.json Examples/RouteContracts/mapping.json Examples/RouteContracts/Catalog.json`. Для дополнительной проверки BDD в SpecGraph укажите в конце пути к его Python и корню проекта. Если узел или mapping изменились, проверьте изменения и обновите соответствующие поля в `locator` паспорта. Затем пересоберите снимок командой `generate-trial` с теми же аргументами и повторите `verify-trial`.

### M4 · Запись при верном маршруте

В [пилоте M4](Examples/RouteEffects/README.md) все шесть вызовов возвращают `coast`. Если адаптер закрыл дорогу после снимка, наблюдатель видит `changed`. Если он успел открыть её снова, обе записи видны только в счётчике теста. Полный запуск создаёт `effects/report.json`, а `--expect-fixture filtered` пропускает M4. [Узел 0028](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0028.yaml) и [узел M3](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0027.yaml) прошли [ревью пяти критериев](.specgraph-workspace/docs/reviews/m3-m4-lifecycle.md). Оба имеют статус `reviewed`. Допуск свидетельств остаётся `not_evaluated`.

## Проверка Core MVP

[Сверка по критериям](.specgraph-workspace/docs/reviews/0007-core-mvp/review.md) связывает 38 требований в девяти черновиках на ревизии `1c8a745f` с наблюдениями и ограничениями. Дроби в заголовках Core показывают, сколько критериев удалось проверить на той ревизии. Два вопроса остались открытыми. Как трактовать устаревание состояния при выборе маршрута? Сможет ли другой человек повторить проверку той же записи без доступа к проекту?

Для поиска по адресу нужен полный Git-клон с указанной в отчёте ревизией. Задайте `sg` равным пути к доверенной копии SpecGraph с её Python-окружением.

```sh
"$sg/.venv/bin/python" -B Tools/check-core-review.py "$sg" --criterion 'SPECLINK-SPEC-0015#/acceptance/1'
```

Команда читает критерий и заметки к проверке. Для нового запуска используйте [пример с доставкой](Examples/Dispatch/README.md).

[План из шести этапов](.specgraph-workspace/docs/proposals/0007-core-mvp.md) связывает два вопроса. Как увидеть подмену аргумента, даже если итоговый ответ верен? Как проверить это в собственном Swift-проекте, сохранив ядро SpecLink без изменений?

В [инвентаризации](.specgraph-workspace/docs/reviews/0007-core-mvp/inventory.md) сопоставлены шесть предложений и результаты пилотов. Первоначальная проверка выявила зависимость от локальных пакетов. [Core 5](.specgraph-workspace/docs/reviews/0007-core-mvp/core-5.md) отделяет публичный SwiftPM-продукт для приложения от инструментов разработки. [Воспроизвести проверку графа и эксперименты](.specgraph-workspace/docs/reviews/0007-core-mvp/replay.md).

В [отдельном Swift-проекте](Examples/Dispatch/README.md) правило выбирает экспресс-доставку. Шаблон печатает `EXPRESS`, даже если в функцию передан обычный тариф. Тест надписи проходит в обоих случаях. [Отчёт Core 6](.specgraph-workspace/docs/reviews/0007-core-mvp/core-6.md) показывает, что именно получила функция и где потерялось наблюдение.

## Установка в приложение

Для отдельного [RuntimeClient с моделью турникета](https://github.com/0al-spec/SpecLink/blob/d2f1b78d021ed47392e5c1f9238ee489efe5ab6d/Examples/RuntimeClient/Run.swift) на Swift 6.4 достаточно корневого продукта `SpecLinkRuntime` без внешних зависимостей. В `Package.swift` укажите ту же ревизию, что и в примере.

```swift
// dependencies
.package(url: "https://github.com/0al-spec/SpecLink.git",
         revision: "d2f1b78d021ed47392e5c1f9238ee489efe5ab6d")

// target dependencies
.product(name: "SpecLinkRuntime", package: "SpecLink")
```

В клиенте используйте `import SpecLinkRuntime`. В [примере с OutcomeCheck](Developer/README.md#check-the-first-effect) модель принимает команду на открытие, но при заклинивании защёлка остаётся закрытой.

Для макросов, тестов, генератора и `SpecEvidence` следуйте [инструкции Developer](Developer/README.md#install). Приложение Lane и инструменты Developer используют ту же ревизию `SpecLinkRuntime`, что и отдельный клиент. В [Host](Host/Package.swift) дополнительно собраны демонстрационный Route и тесты репозитория.

## Как связать решение с его использованием

В [примере с @SpecObject](Experiments/SpecObjectFlow/README.md) автор выбирает сервис, подготавливает задание на печать, рисует этикетку и проверяет результат. Макрос SDK добавляет зависимости к типу `Binding`. Индексатор читает Swift-сигнатуры из выбранного target и генерирует `Flow.generated.swift`. Шапка файла указывает, откуда взяты типы, функции, поле входа и порт чтения.

В [TicketGate](Experiments/TicketGate/README.md) необязательные `@Consumes` и `@Produces` сверяют объявленные роли с паспортом и mapping. Отдельные Swift-тесты меняют решение и текст на экране независимо. Так обнаруживается контроллер, который открывает проход по тексту при запрещающем решении.

Для [полной локальной проверки](Experiments/FlowChecks/README.md) на macOS укажите новый каталог за пределами репозитория.

~~~sh
WORK="$(mktemp -d)/flow"
python3 -B -m Experiments.FlowChecks "$WORK"
~~~

## Запуск инструментов разработки

[Как опубликовать стопку PR и проверить её перед слиянием](Design/StackCI.md)

Нужны Swift 6.4, Git, curl, tar, shasum и POSIX shell. Первое выполнение требует сети для получения зависимостей. Из корня клона выполните

```sh
sh Tools/prepare.sh
sh Tools/check-preparation.sh
sh Tools/check.sh --expect-fixture full
sh Tools/check.sh --expect-fixture filtered --filter picksFirstAvailable
sh Tools/check-injection.sh
```

Команда подготовки сверяет SHA-256 архивов SpecificationCore 2.3.0 и FeaturePassport и распаковывает их без изменений. Служебный файл `Dependencies/.speclink-604` фиксирует контрольные суммы `Tools/prepare.sh` и файлов обеих зависимостей. `prepare.sh --verify` повторно проверяет их без сетевого запроса. При устаревшем служебном файле обычный `prepare.sh` может обновить его после сравнения с заново полученными закреплёнными архивами. Если деревья различаются, команда завершается ошибкой и сохраняет существующие зависимости.

Если после обновления исходники в `Dependencies` отличаются от закреплённых, перенесите каталог целиком вместе со служебным файлом в новую резервную папку за пределами рабочей копии. Затем повторите `sh Tools/prepare.sh` и выполните `sh Tools/prepare.sh --verify`.

Каждая попытка `check.sh` получает собственный каталог `.evidence/run.*`. В нём остаются описание targets SwiftPM, контрольные суммы, xUnit, журнал, отчёт, наблюдение и вердикт FeaturePassport. Скрипт печатает путь к отчёту. Отправки данных нет.

| Обязательство | Все тесты | Только `picksFirstAvailable` |
|---|---|---|
| Выбрать первый доступный маршрут | `passed` | `passed` |
| Вернуть пустой результат при отсутствии пути | `passed` | `no_result` |
| Сохранить исходное состояние | `missing_binding` | `missing_binding` |

Третий случай намеренно оставлен без привязки. У второго случая тест существует, а во втором запуске его отсекает фильтр. В обеих попытках локальный вызов может получить `matched_untrusted`. Это означает соответствие наблюдения паспорту. Решение о принятии свидетельства остаётся `not_evaluated`.

`--expect-fixture full|filtered` проверяет ожидаемые статусы таблицы. Вариант `filtered` требует ровно один выполненный тест `picksFirstAvailable()`. Для произвольных фильтров запускайте `check.sh` без `--expect-fixture`, чтобы получить диагностический отчёт.

## Генерация и проверка

```sh
swift build --package-path Host --product spec-catalog --disable-experimental-prebuilts
bin="$(swift build --package-path Host --show-bin-path)"
example=Examples/Route
"$bin/spec-catalog" generate "$example/Workspace" "$example/passport.json" "$example/mapping.json" Catalog.json
"$bin/spec-catalog" verify "$example/Workspace" "$example/passport.json" "$example/mapping.json" Catalog.json
```

`generate` обновляет [Catalog.json](Catalog.json) явно. `verify` повторяет вычисление и сравнивает байты без записи. При изменении YAML сначала обновите и проверьте привязку в паспорте. Обычный плагин SwiftPM читает только локальный снимок. `Tools/check.sh` дополнительно проверяет его по входам перед сборкой примера.

Для своего проекта укажите корень workspace, содержащий `specgraph.project.yaml`, и локальные пути паспорта и mapping. Используйте отдельный файл результата. Профиль рассчитан на выбор одного элемента и одного критерия, одного `implements` с именованным сценарием в узле со статусом `reviewed` и одной точки `fp.feature.code_path.executed`. Формат locator других провайдеров остаётся в их ведении. Повторяющиеся поля JSON отклоняются до проекции. Поле `requires` в сценарии относится к экспериментальному профилю SpecLink. Пример содержит минимальные синтетические документы.

Индексатор ищет точные совпадения в выбранном локальном отчёте. Подставьте путь, который напечатал `check.sh`.

```sh
report=.evidence/run.XXXXXXXX/report.json
"$bin/spec-index" --find "$report" DEMO-SPEC-0001
"$bin/spec-index" --find "$report" deterministic-selection
"$bin/spec-index" --find "$report" missing_binding
swift test --package-path Host --traits CoreTracing --disable-experimental-prebuilts --disable-xctest
```

## Какое решение приняло правило

Вызов функции, которая создаёт правило, ещё ничего не говорит о выборе маршрута. Если приложение уже записывает решение через FeaturePassport, его можно прочитать из событий одной операции. После сборки `spec-index` попробуйте это на [синтетическом примере](Examples/Route/Decision).

```sh
bin="$(swift build --package-path Host --show-bin-path)"
example=Examples/Route
"$bin/spec-index" --decision "$example/Workspace" "$example/passport.json" \
    "$example/mapping.json" "$example/Decision/request.json" "$example/Decision/selected.json"
```

| Поле | В примере | Что оно означает |
|---|---|---|
| `result` | `success` | Вычисление завершилось успешно |
| `ruleMatch` | `matched` | Условие выполнилось |
| `decision` | `coast` | Приложение сообщило о выборе прибрежного пути |

При отсутствии пути допустимы `success`, `no_match` и `no_route` вместе. Если убрать последний аргумент команды, читатель сообщит, какого события не хватает. Точка входа из `--passport` сама по себе не содержит ответа правила.

Для своего прогона возьмите `operationID`, `artifactDigest` и `ruleID` из плана запуска и сведений о сборке независимо от проверяемых событий. После запроса перечислите файлы наблюдений одной операции. Читатель заново строит каталог и требует ровно одно решение для выбранной точки. `matched_untrusted` означает, что данные согласуются с паспортом. Для проверки, что выбран **первый** доступный путь, понадобится ещё порядок кандидатов и результат проверки каждого из них.

[Предложение 0002](.specgraph-workspace/docs/proposals/0002-observed-decision.md) описывает замысел проверки. [Узел 0002](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0002.yaml) задаёт её критерии и сценарии.

## Какой маршрут использовало приложение

Команда `--verify-selection` проверяет попытки, решение и итоговое событие приложения вместе. В [синтетическом примере](Examples/Route/Selection) проверяются три пути. Первый закрыт, второй и третий открыты. Правило говорит «первый доступный». Приложение должно вернуть второй путь, даже если третий тоже подходит.

```sh
bin="$(swift build --package-path Host --show-bin-path)"
example=Examples/Route
"$bin/spec-index" --verify-selection "$example/Workspace" "$example/passport.json" \
    "$example/mapping.json" "$example/Selection/request.json" "$example"/Selection/event-*.json
```

| Данные | Ожидаемый результат | Код выхода |
|---|---|---|
| Полный журнал из примера | `consistent`, компонент `coast`, ссылка `candidate:1:route` | 0 |
| Отсутствует пятое событие | `missing_evidence` с номером и именем ожидаемого элемента | 2 |
| Итог ссылается на третий или несуществующий путь | `selected_candidate_reference mismatch` с обеими ссылками | 1 |
| Все попытки дали `no_path` | Требуются `no_match`, `no_route` и итог `no_path` без полей выбора | 0 при согласии |

Заполните [план](Examples/Route/Selection/request.json) по конфигурации приложения до проверки. В `selectionPlan.attempts` перечислите по порядку компоненты и соответствующие элементы паспорта, в `finalElement` укажите элемент, который сообщает итог. В этом профиле приложение выполняет все запланированные попытки. Номера кандидатов начинаются с нуля, номера событий — с единицы. Файлы можно передавать в любом порядке.

В [паспорте примера](Examples/Route/passport.json) элемент `route-output` объявляет, какие элементы вызывает (`invokes`) и какое правило вычисляет (`evaluates`). Для этой проверки порядок вызовов в паспорте, план и журнал должны совпасть.

При отказе отчёт в stdout отсутствует, причина выводится в stderr. Команда `--decision` остаётся доступной для чтения отдельного решения. Статус `consistent` означает согласие предъявленных наблюдений вплоть до результата приложения. Для доказательства последующего изменения состояния или подлинности наблюдений нужны отдельные свидетельства.

[Предложение 0003](.specgraph-workspace/docs/proposals/0003-selection-use.md) · [сценарии проверки](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0003.yaml) · [контракт проверки](SpecLink-API.md#проверка-применения-решения).

## Что получил потребитель

В прошлом примере видно решение и итог. Если по ошибке в функцию передали `valley`, а она всё равно вернула `coast`, оба конца совпадут. Режим `--verify-use` проверяет ещё и аргумент, с которым вызвали функцию. [Пример](Sources/RouteDemo/ObservedRoute.swift) запускает настоящий Swift-код на тестовых данных.

```sh
# После подготовки зависимостей из начала README
swift build --package-path Host --product route-demo --disable-experimental-prebuilts
swift build --package-path Host --product spec-index --disable-experimental-prebuilts
sh Tools/check-use.sh
```

Скрипт печатает пути к отчётам в `.evidence/run.*/observed/`. В каталоге каждой операции лежат запрос, исходные события в `trace/`, ответ приложения и отчёт. В [паспорте](Examples/Route/Observed/passport.json) и [плане](Examples/Route/Observed/plan.json) заранее выбраны разные точки наблюдения.

| После трёх проверок дорог | Что записывает пример | Где смотреть в отчёте |
|---|---|---|
| 4. Правило выбрало берег | `Route.coast` | `use.decisionValue.selectedComponent` |
| 5. Функция получила запрос | `request.route == .coast` и ссылка на событие 4 | `use.consumerInput.selectedComponent` |
| 6. Функция вернула ответ | `response.name == "coast"` и ссылка на событие 5 | `final.selectedComponent` |

Для повторной проверки укажите каталог одной операции, который напечатал скрипт.

```sh
run=.evidence/run.XXXXXXXX/observed/selected.XXXXXXXX
bin="$(swift build --package-path Host --show-bin-path)"
example=Examples/Route
"$bin/spec-index" --verify-use "$example/Workspace" "$example/Observed/passport.json" \
    "$example/mapping.json" "$run/request.json" "$example/Observed/plan.json" "$run"/trace/event-*.json
```

В копии события 5 скрипт заменяет `coast` на `valley`. Проверка указывает `demo.route.input`, ожидаемое и фактическое значения, код выхода 1. Удаление события 5 или ссылки на решение даёт `missing_evidence` и код 2. Если все дороги закрыты, согласованные наблюдения `no_path` дают код 0.

Чтобы получить [отчёт Core 1](.specgraph-workspace/docs/reviews/0007-core-mvp/core-1.md), замените `--verify-use` на `--report-use` в команде выше. Если на входе оказался `valley`, а запись о возврате потерялась, в JSON останутся оба факта. Статус `inconsistent` укажет на доказанное расхождение. В `matches` можно увидеть, какие значения совпали. Команда печатает отчёт и при ненулевом коде выхода. У некорректного запроса или смешанных операций вердикта нет.

План закреплён по SHA-256 в [шаблоне запроса](Examples/Route/Observed/request.json.in). Скрипт добавляет ID операции и SHA-256 собранного `route-demo` до запуска. Старый режим отклоняет запрос с `usePlanDigest`. Для прежнего журнала из пяти событий доступна только проверка согласия результата.

Граница наблюдения — возврат из `ObservedRoute.respond`. Значения могут совпасть и при повторном вычислении ответа. Ревизия `fixture` заявлена самим примером. Режим остаётся `provider_reported`, а допуск свидетельства — `not_evaluated`.

## Какое задание подготовил Supervisor

В [эксперименте со SpecGraph](Experiments/SupervisorPrompt/README.md) проверяем, совпадает ли выбранный узел с заданием внутри промпта. При искусственной подмене цели оба движка выдали один и тот же ошибочный текст. Независимая проверка обнаружила расхождение, хотя ID задачи везде остался верным.

В [прогоне через FeaturePassport](Experiments/SupervisorPrompt/README.md#проверка-через-featurepassport) то же ядро проверяет выбор, вход `build_prompt` и выпущенные байты. При смене задачи во время подготовки Supervisor удержал весь промпт. После обновления состояния он выдал новую задачу. Проверка выполняется локальным тестом на изолированной копии.

[Проверка Core 2](.specgraph-workspace/docs/reviews/0007-core-mvp/core-2.md) доступна через библиотеку `SpecEvidence`. Методы `UseVerifier.route`, `.supervisor` и `.local` проверяют ссылки между событиями одинаково. Своё сравнение можно подключить через `LocalUseProfile`. Команда `spec-index --report-prompt` сверяет выданное задание с исходным ID, заголовком, полной целью и разрешённым путём.

В [текущем Swift API](Developer/README.md#read-supervisor-evidence) для `terminal.json` и `stdout` используется `EvidenceFile`. Пример с `Data?` в отчёте Core 2 относится к прежней версии. [Проверка отдельным приложением](.specgraph-workspace/docs/reviews/0007-core-mvp/prompt-release.md#public-api-trial) охватывает пустой файл, потерю файла, противоречащий отказу вывод и ошибку чтения.

Для Swift-вызовов [Core 3](.specgraph-workspace/docs/reviews/0007-core-mvp/core-3.md) добавляет `DecisionFlow.observe` и `observeAsync`. Можно проследить выбранное значение, фактический аргумент после преобразования и возврат. Два одновременных вызова с одинаковым результатом получают разные ID. Если очередь заполнена, обработчик пропуска получает только сведения о событии.

## Как связать решение с результатом в своём проекте

[Пример Lane](Examples/Lane/README.md) использует локальный критерий FeaturePassport. Команды `spec-catalog generate-local` и `verify-local` связывают его с конкретными Swift-ролями и модулем тестов. Скрипт `Tools/run-client-tests.sh` собирает отчёт из нового запуска и сверяет исходники до и после тестов. [Узел Core 4](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0013.yaml) задаёт требования к таким привязкам.

[Предложение 0005](.specgraph-workspace/docs/proposals/0005-decision-use.md) объединяет два примера через FeaturePassport. Оно разделяет два вопроса. Совпадает ли результат с решением? Видели ли мы, какое значение получил потребитель? Для второго ответа нужен отдельный факт на входе в прикладной код.

[Запускаемый пример](Design/DecisionUse/README.md#первый-сценарий-подключения) показывает два вызова с одинаковым ответом и разными аргументами. Для него достаточно одной зависимости `SpecLinkRuntime`. Далее в руководстве показано, как подключить проверку по паспорту.

### M9 · Дошло ли решение до получателя

В [примере Lane](Developer/README.md#follow-an-asynchronous-decision) очередь принимает номер полосы, и на табло появляется «2». Это происходит даже при потере связи с решением и при отправке на чужое табло. Чтобы различить эти случаи, приложение передаёт вместе с сообщением `DeliveryMessage`, фиксирует чтение и отмечает запись в самой модели.

`ReceiverPlan.review` берёт [паспорт приложения и план](Examples/Lane/Adoption/delivery_fixture.py), проверяет их до чтения журнала и показывает, где оборвалась цепочка. Если наблюдение потеряно, отчёт оставляет пробел. Тот же отчёт можно получить [командой `spec-index --report-delivery`](Developer/README.md#use-the-installed-reader). [Описание M9](Design/DecisionUse/AsyncDelivery.md) разбирает также два равных сообщения, которые приходят в обратном порядке.

## Что проверяется в исходниках

Для выбранного элемента нужен один Swift anchor с каноническим путём от корня репозитория. Индексатор сравнивает относительный путь и имя символа с декларацией паспорта. По умолчанию корнем служит рабочий каталог команды. Его можно указать явно через `spec-index --root REPOSITORY`. Абсолютные пути к индексируемым файлам внутри этого корня переводятся в относительные. Выход за пределы корня отклоняется.

Макрос записывает координаты фактической Swift-декларации (`path`, `symbol`, `line`, `column`). Читатель журнала сверяет их с единственной размеченной декларацией, чей путь и символ соответствуют паспорту. При сборке примера `check.sh` получает список всех исходных Swift-файлов targets `RouteExample`, `RouteDemo` и `RouteTests` из `swift package describe`. Журналы прежнего формата без координат требуется создать заново. Физический путь файла в JSONL относится к локальной сборке, а в отчёте сохраняется относительный путь.

Ревизия кода сохраняется как заявление паспорта. Разрешение символа в Git на указанной ревизии остаётся отдельной проверкой.

## Границы прототипа

Отпечаток каталога связывает числовой код с точными байтами снимка. Смена привязки, сценария, ревизии или workspace выявляется при сверке. Это локальная проверка согласованности. Подлинность производителя, наличие кода в опубликованной сборке и достижение бизнес-результата требуют отдельных свидетельств. Проверка локального клиента поддерживает один модуль реализации и один модуль Swift Testing. У исходного примера Route отдельный профиль.

Требования к каталогу собраны в [узле 0001](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0001.yaml), а к проверке тестов Route — в [узле 0041](.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0041.yaml). [Исходное предложение](.specgraph-workspace/docs/proposals/0001-pinned-catalog.md) объясняет выбор модели. [Проект API](SpecLink-API.md) описывает исполнение, протоколы и дальнейшие эксперименты, включая WASI. См. также [лицензии зависимостей](THIRD-PARTY-NOTICES.md).
