# Клинок Рассвета (Unity)

3D аниме экшен RPG. Проект лежит в ветке `unity-game`, папка `game/`. Бот на ветке `main` не затронут.

## Как получить APK
1. Один раз настрой лицензию Unity (ниже).
2. Любой коммит в ветку `unity-game` запускает сборку (вкладка Actions → «Unity Android build»).
3. Готовый APK: Actions → последний запуск → Artifacts → `klinok-rassveta-apk`.

## Лицензия Unity Personal (один раз)
1. Actions → «Unity activation file» → Run workflow. Скачай артефакт `.alf`.
2. Активируй его по инструкции GameCI: https://game.ci/docs/github/activation
   (на сайте Unity загружаешь `.alf`, получаешь `.ulf`).
3. Репозиторий → Settings → Secrets and variables → Actions → New repository secret:
   - `UNITY_LICENSE` — всё содержимое файла `.ulf`
   - `UNITY_EMAIL` — почта Unity-аккаунта
   - `UNITY_PASSWORD` — пароль Unity-аккаунта
4. Запусти «Unity Android build» (Run workflow).

Пароль и лицензия хранятся только в секретах GitHub и в коде не видны.
