# 091 — Mandatory pre-export gate / обязательные проверки

On every main push and manual desktop build, the workflow uses the same commit in a second, sparse, disposable checkout. Selected critical test scripts are loaded only in that isolated directory outside the export project; the actual runtime checkout still excludes tests and has no Godot cache when export starts. The Godot editor and desktop templates remain the pinned, verified version. Failed shell/engine exits, logged script/engine errors, explicit failing checks, absent pass markers and timeouts all stop the job before the three artifacts are uploaded. The full regression and long five-boss matrix are still independent opt-in workloads.

На каждом коммите main и ручной сборке запускается короткий обязательный шлюз на том же SHA в отдельной временной sparse-копии. Тестовые сцены не попадают в экспортный проект. Проверка локализации, защита будущих архивов и два обычных запуска с физическими клавишами, паузой, настоящим заклинанием, естественным Normal, захватом, переносом, броском и настоящим принятым даром. Отсутствие результата, авария, ошибка скрипта, отрицательная проверка или таймаут блокируют экспорт и загрузку пакетов. Полная регрессия и матрица остаются отдельными.

## Run locally

Use the isolated runtime + selected test file list from the workflow, with Godot 4.7.2:

```sh
GODOT=/absolute/path/to/godot bash tools/ci/critical-gate.sh
```

The script isolates XDG profiles for every launch, never reads a real player profile and never packages test files. The developer-only `--reuse-import` option requires an existing imported test copy and is never used in CI. It is for a deliberate negative-control run after the copy was imported (for example, disable archive future-rotation protection only in the disposable copy and verify the actual storage test rejects it). Never apply the negative-control edit to the release checkout.

Initial full combat-integration gate was too slow under the contended cloud (180s timeout despite the preceding checks passing); it was replaced with the compact real native F5 input/spell/pause/receipt journey, not by weakening the full combat regression. Isolated sparse candidate: 18 archive checks + 20 native EN seed14 + 21 native RU seed31 = 59/59 passed, static 817 message translation check clean. Same normal receipt path, three actual credited energy without an artificial meter checkpoint. This is a functional headless gate, not a human visual/playability or GPU performance test.

Negative control: in a separate already-imported disposable copy, intentionally replaced only `_protected_archive_present()` with `return false`. The *same* critical gate with developer-only `--reuse-import` exited **1** on the first storage scene (18 checks, 10 deliberate failures including future backup/pending adapter protection); neither native journey was started. Direct same scene also exited 1. Earlier negative cold imports timed out under concurrent load, also failed closed; no thresholds or assertions weakened. The positive CI-mode (no `--reuse-import`) ended `CRITICAL GATE: ALL PASS`.
