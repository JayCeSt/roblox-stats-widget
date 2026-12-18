# Roblox Stats Widget

A small desktop widget for Windows 11 that shows live stats for any Roblox experience: players online right now, visits, favorites, likes and max players per server. With an optional Open Cloud API key it also shows daily active users, daily Robux revenue, D1 retention, average session length and your analytics funnels.

It also shows what went up or down in the last 24 hours (green +X, red −X) and a chart of players by hour.

It uses a frosted "liquid glass" look, has no Windows title bar, can be pinned on top of other windows, and its layout adapts as you resize it.

> Not affiliated with, endorsed by or sponsored by Roblox Corporation. "Roblox" is a trademark of Roblox Corporation.

## Install

1. Download `RobloxLive.zip` from the [latest release](../../releases/latest) and unzip it anywhere.
2. Double-click `Roblox Live.cmd`. If Windows SmartScreen appears, choose **More info**, then **Run anyway**.
3. On first run, paste a link to your game (for example `https://www.roblox.com/games/123456789/Your-Game`) or just its place id.

Nothing is installed. To remove it, turn off "start with Windows" in the settings, then delete the folder, any shortcuts you made and `%APPDATA%\RobloxLive`.

## Using it

- **Move:** drag the top bar with the game name.
- **Resize:** drag any edge or the bottom-right corner. Narrow is a vertical list, wide puts the player count next to the tiles, short shows only the key numbers.
- **Pin:** the pin button keeps the widget above other windows.
- **Refresh:** click the bottom bar or press F5. It also refreshes on its own every 30 s to 5 min.
- **Settings:** switch games, refresh interval, API key, funnel, start with Windows, desktop and Start menu shortcuts.

Position, size and pin state are remembered between runs.

## 24-hour changes and the hourly chart

Roblox's public endpoints give only current numbers, no history. So the widget saves a sample on every refresh to `%APPDATA%\RobloxLive\history` (35 days kept) and compares against the value from 24 hours earlier. It records only while it is running, so on the first day changes show as "since HH:MM" and the chart fills up over time.

With an Open Cloud API key, the hourly chart is filled straight away from Roblox's `PeakConcurrentPlayers` metric (hourly, kept by Roblox for 28 days).

## Analytics and funnels (optional)

Create an Open Cloud API key in the Creator Hub with the `universe.analytics:read` permission and add your experience to it. Paste it in the widget's settings. Funnels appear once your game logs funnel steps with `AnalyticsService:LogOnboardingFunnelStepEvent` or `LogFunnelStepEvent`.

## How it works

- `RobloxLive.ps1` (Windows PowerShell 5.1, built into Windows) starts a tiny HTTP server bound to `localhost` only, protected by a random token for each run. It forwards requests only to `apis.roblox.com`, `games.roblox.com`, `thumbnails.roblox.com` and `*.rbxcdn.com`.
- The window is a borderless WinForms form hosting WebView2, the Edge engine that ships with Windows 11. If WebView2 can't start, the widget falls back to an Edge app window.
- Public stats come from Roblox's public web endpoints and need no account. Analytics use the Open Cloud Analytics Query API.
- Your settings and API key are stored only on your PC in `%APPDATA%\RobloxLive\config.json`. The key is sent only to `apis.roblox.com`. Errors are logged to `%APPDATA%\RobloxLive\log.txt`.

## Repository layout

| File | What it is |
| --- | --- |
| `RobloxLive/RobloxLive.ps1` | Local server, window host and Windows integration |
| `RobloxLive/index.html` | The widget UI (HTML, CSS, JS in one file) |
| `RobloxLive/Roblox Live.cmd` | Launcher |
| `RobloxLive/RobloxLive.ico` | App icon |
| `RobloxLive/CZYTAJ.txt` | Polish readme bundled in the zip |

The release zip also contains a `wv2` folder with `Microsoft.Web.WebView2.Core.dll`, `Microsoft.Web.WebView2.WinForms.dll` and `WebView2Loader.dll` (x64, arm64, x86) from Microsoft's official [Microsoft.Web.WebView2](https://www.nuget.org/packages/Microsoft.Web.WebView2) NuGet package, version 1.0.4370.26, under its own license (`wv2/LICENSE-WebView2.txt`). To run from source with the borderless window, put those files in `RobloxLive/wv2/` in the same layout. Without them the widget opens in an Edge app window.

The UI is in Polish.

## Po polsku

Widget na pulpit Windows 11 ze statystykami dowolnej gry Roblox na żywo: ilu graczy gra teraz, wizyty, ulubione, polubienia, zmiany z 24 godzin, wykres graczy po godzinach, a z kluczem Open Cloud także dzienni gracze, Robux, retencja D1 i lejki.

1. Pobierz `RobloxLive.zip` z [najnowszego wydania](../../releases/latest) i rozpakuj.
2. Kliknij dwa razy `Roblox Live.cmd`. Jeśli pojawi się „Windows ochronił ten komputer”, wybierz „Więcej informacji”, potem „Uruchom mimo to”.
3. Przy pierwszym uruchomieniu wklej link do swojej gry.

Okno przesuwasz za górny pasek, rozmiar zmieniasz za krawędzie, pinezka trzyma widget na wierzchu. Ustawienia i klucz API zostają tylko na Twoim komputerze. Projekt nie jest powiązany z Roblox Corporation.

## License

MIT, see [LICENSE](LICENSE). The bundled WebView2 SDK files are © Microsoft and covered by their own license.
