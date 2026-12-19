# SpecLink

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

## Запуск

Нужны Swift 6.4, Git, curl, tar, shasum и POSIX shell. Первое выполнение требует сети для получения зависимостей. Из корня клона выполните

```sh
sh Tools/prepare.sh
sh Tools/check.sh
sh Tools/check.sh --filter picksFirstAvailable
sh Tools/check-injection.sh
```

Подготовка сверяет архивы зависимостей и применяет локальные патчи SpecificationCore. Каждая попытка `check.sh` получает собственный каталог `.evidence/run.*`. В нём остаются контрольные суммы, xUnit, журнал, отчёт, наблюдение и вердикт FeaturePassport. Скрипт печатает путь к отчёту. Отправки данных нет.

| Обязательство | Все тесты | Только `picksFirstAvailable` |
|---|---|---|
| Выбрать первый доступный маршрут | `passed` | `passed` |
| Вернуть пустой результат при отсутствии пути | `passed` | `no_result` |
| Сохранить исходное состояние | `missing_binding` | `missing_binding` |

Третий случай намеренно оставлен без привязки. У второго случая тест существует, а во втором запуске его отсекает фильтр. В обеих попытках локальный вызов может получить `matched_untrusted`. Это означает соответствие наблюдения паспорту. Решение о принятии свидетельства остаётся `not_evaluated`.

## Генерация и проверка

```sh
swift build --product spec-catalog --disable-experimental-prebuilts
bin="$(swift build --show-bin-path)"
example=Examples/Route
"$bin/spec-catalog" generate "$example/Workspace" "$example/passport.json" "$example/mapping.json" Catalog.json
"$bin/spec-catalog" verify "$example/Workspace" "$example/passport.json" "$example/mapping.json" Catalog.json
```

`generate` обновляет [Catalog.json](Catalog.json) явно. `verify` повторяет вычисление и сравнивает байты без записи. При изменении YAML сначала обновите и проверьте привязку в паспорте. Обычный плагин SwiftPM читает только локальный снимок. `Tools/check.sh` дополнительно проверяет его по входам перед сборкой примера.

Для своего проекта укажите корень workspace, содержащий `specgraph.project.yaml`, и локальные пути паспорта и mapping. Используйте отдельный файл результата. Профиль рассчитан на один элемент и один критерий, один `implements` с именованным сценарием в узле со статусом `reviewed` и одну точку `fp.feature.code_path.executed`. Поле `requires` в сценарии относится к экспериментальному профилю SpecLink. Пример содержит минимальные синтетические документы.

Индексатор ищет точные совпадения в выбранном локальном отчёте. Подставьте путь, который напечатал `check.sh`.

```sh
report=.evidence/run.XXXXXXXX/report.json
"$bin/spec-index" --find "$report" DEMO-SPEC-0001
"$bin/spec-index" --find "$report" deterministic-selection
"$bin/spec-index" --find "$report" missing_binding
swift test --traits CoreTracing --disable-experimental-prebuilts --disable-xctest
```

## Что проверяется в исходниках

Для выбранного элемента нужен один Swift anchor. Индексатор сравнивает относительный путь и имя символа с декларацией паспорта. Передавайте пути от корня репозитория. Ревизия кода сохраняется как заявление паспорта. Разрешение символа в Git на указанной ревизии остаётся отдельной проверкой.

## Границы прототипа

Отпечаток каталога связывает числовой код с точными байтами снимка. Смена привязки, сценария, ревизии или workspace выявляется при сверке. Это локальная проверка согласованности. Подлинность производителя, наличие кода в опубликованной сборке и достижение бизнес-результата требуют отдельных свидетельств. Индексатор ограничен примером Swift Testing в модуле `RouteTests`.

[Предложение](.specgraph-workspace/docs/proposals/0001-pinned-catalog.md) и [черновик SPECLINK-SPEC-0001](.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0001.yaml) открыты для обсуждения. [Проект API](SpecLink-API.md) описывает исполнение, протоколы и дальнейшие эксперименты, включая WASI. См. также [лицензии зависимостей](THIRD-PARTY-NOTICES.md).
