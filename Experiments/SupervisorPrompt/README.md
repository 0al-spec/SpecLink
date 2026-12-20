# Какое задание подготовил Supervisor

[Предложение 0004](../../.specgraph-workspace/docs/proposals/0004-supervisor-prompt-use.md) · [Три сценария](../../.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0004.yaml)

У двух задач одинаковый приоритет. У первой цель — перечислить возвращённые товары для квитанции. У второй — напечатать адресную этикетку для отправки. Что получит агент, если выбор верен, а общий для Python и Swift генератор промпта перепутает задачи?

## Результаты локального эксперимента

| Условие | Выбрано | В промпте | Результат проверки |
|---|---|---|---|
| Равный приоритет | 9001 | Квитанция | Совпали ID, название, цель и путь |
| У первой задачи `maturity: 0.10` | 9002 | Отправка | Все четыре поля переключились на вторую задачу |
| Подмена узла в генераторе | 9001 | Отправка | Обнаружены четыре расхождения |
| Подмена только цели | 9001 | Квитанция с инструкцией напечатать этикетку | Обнаружено расхождение в цели |
| Цель изменена в YAML во время подготовки | 9001 | Вывод пуст | Supervisor вернул `stale_preview`, код 2. Повтор со старым состоянием тоже отклонён |

Подмены внесены в памяти процесса эксперимента. В обоих случаях два заголовка сохранили `SG-SPEC-9001`, Python и Swift выдали одинаковый текст и завершились с кодом 0. По одному сравнению движков ошибка осталась бы невидимой. В обычных запусках подмены не наблюдалось.

Изменение цели в YAML сохранило `snapshot_sha256` и выбранный ID. Изменился `state_sha256`, который учитывает текст задачи. Поэтому для повторного использования решения одного снимка ранжирования недостаточно.

## Воспроизведение

Нужны локальный Git-репозиторий [SpecGraph](https://github.com/0al-spec/SpecGraph/tree/a7531de82c0fd30160fd0c08c6c3cb76497c21b1) с указанным коммитом, его окружение Python 3.12 с PyYAML и Swift. Запускать из корня SpecLink в Bash. Укажите в `SCRATCH` существующий каталог для локальных сборок и в `SWIFTPM_CACHE` путь к кешу SwiftPM. По умолчанию SpecGraph лежит рядом со SpecLink.

```bash
set -euo pipefail
sg="${SG:-../SpecGraph}"
py="$sg/.venv/bin/python"
pin=a7531de82c0fd30160fd0c08c6c3cb76497c21b1
work=$(mktemp -d "${SCRATCH:?}/prompt.XXXXXXXX")
export TMPDIR="$work/tmp" CLANG_MODULE_CACHE_PATH="$work/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$work/module-cache"
mkdir -p "$work/source" "$TMPDIR"
git --no-replace-objects -C "$sg" archive "$pin" | tar -xf - -C "$work/source"

opts=(--package-path "$work/source/tools/swift/SpecGraphKit"
      --scratch-path "$work/swiftpm" --cache-path "${SWIFTPM_CACHE:?}"
      --disable-automatic-resolution --disable-experimental-prebuilts)
swift build "${opts[@]}" --product s4-preflight -j 4
binary="$(swift build "${opts[@]}" --show-bin-path)/s4-preflight"
shasum -a 256 "$binary" > "$work/binary.sha256"
digest=$(cut -d ' ' -f 1 "$work/binary.sha256")

pilot=Experiments/SupervisorPrompt
"$py" -EsB -m unittest discover -s "$pilot"
"$py" -EsB "$pilot/pilot.py" --specgraph "$sg" --preflight "$binary" \
    --sha256 "$digest" --scratch "$work" > "$work/pending.json"
mv "$work/pending.json" "$work/report.json"
cat "$work/report.json"
```

Каждый запуск заново экспортирует исходники из Git, создаёт временный workspace и сверяет вывод штатного CLI с контрольным запуском под наблюдением. Встроенный в эксперимент наблюдатель перехватывает решение на входе в `full_dry_run` и узел на входе в `build_prompt`. Он отдельно читает выпущенный текст. Разбор рассчитан на эти два примера и точную версию формата.

В отчёте `tied` и `switched` содержат решение и результаты для двух вариантов приоритета. В каждом случае `trace` показывает выбранный ID, привязанный узел и ID, переданный генератору. Поле `differences` перечисляет расхождения с ожидаемым документом. Код 0 означает, что все контрольные случаи дали ожидаемый результат, включая обнаружение обеих подмен. Другой результат, отсутствующий документ на успешном пути или неверный SHA-256 прерывает проверку.

Локальная проверка 20 декабря 2026 года выполнена на Apple Silicon со Swift 6.4 и Python 3.12.11. Два запуска с одним бинарником дали побайтово одинаковые отчёты. После сборки в новом каталоге в отчёте изменился только SHA-256 бинарника. Заведомо неверный отпечаток привёл к `preflight_digest_mismatch` без отчёта. Сверка с локальным отпечатком позволяет обнаружить замену файла после сборки. Происхождение компилятора и сборки независимо не проверялось.

Граница эксперимента — подготовленный текст в `--dry-run`. Агент не запускался. Наблюдения остаются `provider_reported`, `admission: not_evaluated`. Эксперимент не меняет `spec-index` или SpecGraph.
