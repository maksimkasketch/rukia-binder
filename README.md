# Rukia Binder

Биндер для Majestic RP на Windows x64. Включает подстановку текста по триггерам, быстрое меню, статистику и игровые справочники. Для запуска используется Microsoft Edge WebView2 Runtime.

## Сборка

```powershell
pwsh -File scripts/Build.ps1
```

Скрипт загружает AutoHotkey 2.0.19 и Ahk2Exe 1.1.37.02a2, сверяет контрольные суммы архивов и запускает тесты перед сборкой. Готовые `RukiaBinder.exe` и `RukiaBinder.exe.sha256` находятся в `dist`. GitHub Actions собирает те же файлы и прикладывает их к запуску workflow. Релиз оформляется отдельно.

При запуске собранный EXE использует профиль `%APPDATA%\Binder`. Для проверки чистой установки задайте переменную `RUKIA_BINDER_PROFILE` с путём к отдельной папке. Для запуска из исходников откройте `src/RukiaBinder.ahk` в AutoHotkey v2 x64. Исходная версия хранит локальные данные в `data` рядом с папкой `src`.

## Проверки интерфейса

```powershell
npm ci --prefix tests
npm test --prefix tests
```

Проверки открывают все разделы, вкладки настроек и быстрое меню в установленном Microsoft Edge. Сетевые данные для браузерного теста берутся из локальных файлов и тестовых записей.

## Происхождение исходников

Исходный выпуск [v3.26](https://github.com/maksimkasketch/rukia-binder/releases/tag/v3.26) содержал EXE. AutoHotkey-скрипт восстановлен из ресурса `RT_RCDATA/1` файла `RukiaBinder1.exe`. HTML, JavaScript, справочники, шрифты, изображения и загрузчик WebView2 восстановлены из именованных ресурсов того же EXE. Профиль пользователя при восстановлении исходников не использовался.

- SHA-256 исходного EXE — `9088eedc91916616ae211ac569368cd1558d1c403e3c81684eace3d9b1df5d43`.
- Загрузчик WebView2 — Microsoft WebView2 SDK 1.0.4022.49. Восстановленная обёртка WebView2 и Promise поставлялись в скрипте v3.26.
- Парсер JSON — [thqby/ahk2_lib, 06aed7a](https://github.com/thqby/ahk2_lib/tree/06aed7a1c42f754dfcb67962d055311a480d0848), [лицензия MIT](src/lib/JSON.LICENSE).
- Среда выполнения в EXE — [AutoHotkey v2.0.19](https://github.com/AutoHotkey/AutoHotkey/tree/v2.0.19). Компилятор — [Ahk2Exe 1.1.37.02a2](https://github.com/AutoHotkey/Ahk2Exe/tree/Ahk2Exe1.1.37.02a2).

[Заметки к v3.31](docs/v3.31.md) · [Заметки к v3.30](docs/v3.30.md) · [Заметки к v3.29](docs/v3.29.md) · [Заметки к v3.28](docs/v3.28.md) · [Заметки к v3.27](docs/v3.27.md)
