# Roblox Stats Widget

A small desktop widget for Windows 11 that shows live stats for any Roblox experience: players online right now, visits, favorites, likes and max players per server. With an optional Open Cloud API key it also shows daily active users, daily Robux revenue, D1 retention, average session length and your analytics funnels.

It also shows what went up or down in the last 24 hours (green +X, red −X), a chart of players by hour, what music is playing on your PC with play/pause and skip buttons, your notifications (for example Discord messages), and the Discord voice call you are in with who is talking and how long it has lasted.

The interface is in English and Polish. It follows your Windows display language (English on any non-Polish system), and you can switch it in Settings.

It uses a frosted "liquid glass" look, has no Windows title bar, can be pinned on top of other windows, and its layout adapts as you resize it.

> Not affiliated with, endorsed by or sponsored by Roblox Corporation. "Roblox" is a trademark of Roblox Corporation.

## Install

1. Download [`RobloxLive.zip`](../../raw/main/dist/RobloxLive.zip) and unzip it anywhere.
2. Double-click `Roblox Live.cmd`. If Windows SmartScreen appears, choose **More info**, then **Run anyway**.
3. On first run, paste a link to your game (for example `https://www.roblox.com/games/123456789/Your-Game`) or just its place id.

Nothing is installed. To remove it, turn off "start with Windows" in the settings, then delete the folder, any shortcuts you made and `%APPDATA%\RobloxLive`.

## Using it

- **Move:** drag the top bar with the game name.
- **Resize:** drag any edge or the bottom-right corner. Narrow windows get 2 columns of tiles, wide ones 4.
- **Edit the layout:** press and hold any panel for half a second. Drag panels to reorder them, hide one with **−**, switch its size between small, medium and large, and use **+ Widgets** to turn widgets on or off. The layout is saved.
- **Island:** click the music tile or the pill button in the top bar. The widget melts into a small pill at the top centre of the screen (like the iPhone's Dynamic Island) showing the current song and the time left with the live player count on its left, or just the player count when nothing plays. Hover to expand it with cover art, progress and media buttons; click it to get the full widget back. During a Discord call the music stays where it is and a call section extends to the right; new notifications drop down below the pill.
- **Pin:** the pin button keeps the widget above other windows.
- **Refresh:** click the bottom bar or press F5. It also refreshes on its own every 30 s to 5 min.
- **Tray icon:** the widget has no taskbar button. Its icon sits next to the clock; click it to hide or show the widget, right-click for the menu.
- **Settings:** switch games, refresh interval, language, API key, funnel, notifications, Discord, start with Windows, desktop and Start menu shortcuts.

Position, size, pin state, layout and island mode are remembered between runs.

## Updates

The widget checks [`version.json`](version.json) in this repository every few hours. When a newer version is listed, it dims and shows a big **UPDATE** button. Pressing it downloads `dist/RobloxLive.zip` from this repository, checks its SHA-256 against `version.json`, replaces the app files in its folder and restarts. Settings, games, history and layout live in `%APPDATA%\RobloxLive` and are kept. If anything fails, the old version keeps running. You can also check by hand in Settings.

## 24-hour changes and the hourly chart

Roblox's public endpoints give only current numbers, no history. So the widget saves a sample on every refresh to `%APPDATA%\RobloxLive\history` (35 days kept) and compares against the value from 24 hours earlier. It records only while it is running, so on the first day changes show as "since HH:MM" and the chart fills up over time.

With an Open Cloud API key, the hourly chart is filled straight away from Roblox's `PeakConcurrentPlayers` metric (hourly, kept by Roblox for 28 days).

## Analytics and funnels (optional)

Create an Open Cloud API key in the Creator Hub with the `universe.analytics:read` permission and add your experience to it. Paste it in the widget's settings. Funnels appear once your game logs funnel steps with `AnalyticsService:LogOnboardingFunnelStepEvent` or `LogFunnelStepEvent`.

## More tiles and tools

- **Last 7 days:** peak players for each day, from the history the widget keeps (up to 35 days), plus the best day of the last 30.
- **Servers:** how many public servers are running now, the average players per server and how many are full (first 100 servers).
- **Shortcuts:** open the game page, its Creator Hub overview or its analytics in your browser.
- **CSV export:** Settings > Game > *Save the game's history to a CSV file* puts a file on your desktop that opens in Excel.
- **Alert sound and Do not disturb:** in Settings > Game alerts.

## Custom taskbar (optional, off by default)

Turn on **Custom taskbar** in Settings and a glass bar replaces the Windows taskbar at the bottom of the main screen: Start, search, your game's live player count (click it to show or hide the widget), pinned and open apps (windows of one app share an icon, click again to cycle), the song that is playing, your Discord call, quick settings (Wi-Fi, sound), volume (scroll to change, click to mute), battery on laptops, the clock and "show desktop". It sits exactly where the Windows taskbar was, so maximized windows stop above it, and it hides during full-screen games and videos.

While it is on, the Windows taskbar window is hidden (it does not pop up on hover). The taskbar settings it had before is saved in `%APPDATA%\RobloxLive\taskbar.json` and put back:

- when you turn the option off,
- when you close the widget,
- from the widget's tray menu: **Restore the Windows taskbar**,
- after a crash, the next time the widget starts with the option off,
- at any time with `Przywroc pasek zadan.cmd` in the widget folder, which works even if the widget won't start.

Tray icons next to the clock are not shown on the custom bar; Wi-Fi and sound are in quick settings.

## Control centre on the island

Hover over the island and a control row appears under the music: a slider for the Windows volume (click the speaker to mute) and a stopwatch (click to start or pause, double-click to reset; while it runs, the time also shows on the small island). You can turn the control centre off in Settings.

## Game alerts, records and goals

The island tells you on its own when something happens in your game:

- **Spikes and drops:** the player count rose or fell by at least 25% (and at least 5 players) in about 10 minutes.
- **New record:** more players at once than ever since the widget started tracking the game.
- **Goal reached:** set a player goal in Settings (for example 1000) and the island celebrates when you hit it.
- **Daily summary:** after 9 PM you get the day's peak, average and new visits.

The **Player record** and **Player goal** tiles show the record and your progress, and **My games** lists live players in every game you have added; click one to switch to it. Alerts can be turned off in Settings.

## Notifications on the widget (optional, off by default)

In Settings, choose **Only Discord** or **All** under notifications. When a notification arrives, it drops down below the island for a few seconds and shows the app, the sender and the message (an incoming call gets a green ringing icon); in the full widget a banner slides in at the top. Click it to dismiss. **Hide message text** shows only who wrote. **Show a test notification** plays a sample message, an incoming call and a call on the island, so you can see it without waiting for a real one.

The widget reads your own Windows notification history (`%LOCALAPPDATA%\Microsoft\Windows\Notifications\wpndatabase.db`) read-only, through Windows' built-in SQLite (`winsqlite3.dll`). It only sees notifications that Windows itself shows, so the app's notifications must be turned on in Windows. Nothing is sent anywhere.

## Discord voice calls (optional)

The widget can show the voice channel or call you are in, the server, who is in it (with a green ring on whoever is talking) and how long the call has lasted. On the island the call sits to the right of the song while it lasts.

It talks to the Discord app on your PC through Discord's official local RPC, using a Discord application that you create yourself:

1. Open <https://discord.com/developers/applications> and click **New Application** (any name).
2. Copy the **Application ID** from General Information.
3. Under **OAuth2**, click **Reset Secret** and copy the **Client Secret**.
4. Under **OAuth2 → Redirects**, add `http://localhost` and save.
5. If Discord refuses access, add your own account under **App Testers** and accept the invite.
6. In the widget's Settings, paste both, click **Connect to Discord** and approve the prompt in the Discord app.

It cannot answer or decline calls: Discord's RPC has no way to do that. Discord limits RPC to approved apps and their testers, so this is meant for your own use.

## Security and privacy

- **The API key is optional.** Players online, visits, favorites, likes, the 24-hour changes and the hourly chart all work without it. The key only adds Open Cloud analytics and fills the hourly chart straight away.
- **Make it read-only.** In the [Creator Hub](https://create.roblox.com/dashboard/credentials), create a new API key just for this widget. Add only the analytics API system, choose only the one experience, and give it read access only, nothing that can change your game. If Roblox asks for allowed IP addresses, your own public IP is the safest choice. You can set an expiry date and revoke the key at any time.
- **It stays on your PC.** The key is saved in `%APPDATA%\RobloxLive\config.json`, encrypted with Windows DPAPI for your Windows account, so another user or a copied file can't read it. It is sent only to `apis.roblox.com`. The local server listens on `localhost` only, needs a random per-run token, and forwards requests only to Roblox hosts.
- **Discord secrets** (Client Secret and the login token) are encrypted the same way in `%APPDATA%\RobloxLive\discord.json` and are sent only to `discord.com` to log in. Disconnect in Settings to delete the token.
- **Notifications** are read locally and never leave your PC.
- **It's open source.** Everything the app does is in `RobloxLive.ps1` and `index.html` in this repository, so anyone can check it. The updater only downloads from this repository and checks the SHA-256 before replacing files.

## How it works

- `RobloxLive.ps1` (Windows PowerShell 5.1, built into Windows) starts a tiny HTTP server bound to `localhost` only, protected by a random token for each run. It forwards requests only to `apis.roblox.com`, `games.roblox.com`, `thumbnails.roblox.com` and `*.rbxcdn.com`.
- The window is a borderless WinForms form hosting WebView2, the Edge engine that ships with Windows 11. If WebView2 can't start, the widget falls back to an Edge app window.
- Public stats come from Roblox's public web endpoints and need no account. Analytics use the Open Cloud Analytics Query API.
- Your settings are stored only on your PC in `%APPDATA%\RobloxLive\config.json`, with the API key encrypted (see Security and privacy). Errors are logged to `%APPDATA%\RobloxLive\log.txt`.

## Repository layout

| File | What it is |
| --- | --- |
| `RobloxLive/RobloxLive.ps1` | Local server, window host and Windows integration |
| `RobloxLive/index.html` | The widget UI (HTML, CSS, JS in one file) |
| `RobloxLive/Roblox Live.cmd` | Launcher |
| `RobloxLive/RobloxLive.ico` | App icon |
| `RobloxLive/CZYTAJ.txt` | Polish readme bundled in the zip |
| `dist/RobloxLive.zip` | Ready-to-run build, used by the updater |
| `version.json` | Latest version, zip path and SHA-256 for the updater |

The zip also contains a `wv2` folder with `Microsoft.Web.WebView2.Core.dll`, `Microsoft.Web.WebView2.WinForms.dll` and `WebView2Loader.dll` (x64, arm64, x86) from Microsoft's official [Microsoft.Web.WebView2](https://www.nuget.org/packages/Microsoft.Web.WebView2) NuGet package, version 1.0.4370.26, under its own license (`wv2/LICENSE-WebView2.txt`). To run from source with the borderless window, put those files in `RobloxLive/wv2/` in the same layout. Without them the widget opens in an Edge app window.

## Po polsku

Widget na pulpit Windows 11 ze statystykami dowolnej gry Roblox na żywo: ilu graczy gra teraz, wizyty, ulubione, polubienia, zmiany z 24 godzin, wykres graczy po godzinach, muzyka z przyciskami, a z kluczem Open Cloud także dzienni gracze, Robux, retencja D1 i lejki.

1. Pobierz [`RobloxLive.zip`](../../raw/main/dist/RobloxLive.zip) i rozpakuj.
2. Kliknij dwa razy `Roblox Live.cmd`. Jeśli pojawi się „Windows ochronił ten komputer”, wybierz „Więcej informacji”, potem „Uruchom mimo to”.
3. Przy pierwszym uruchomieniu wklej link do swojej gry.

Okno przesuwasz za górny pasek, rozmiar zmieniasz za krawędzie, pinezka trzyma widget na wierzchu. Przytrzymaj panel, żeby zmienić układ. Kliknij kafelek z muzyką, żeby zamienić widget w wyspę u góry ekranu (z lewej strony pokazuje liczbę graczy). Powiadomienia (np. z Discorda) zjeżdżają pod wyspą, a rozmowa na Discordzie z czasem trwania wysuwa się w prawo obok muzyki. Język ustawia się według Windowsa (polski albo angielski), a zmienisz go w ustawieniach. Nowe wersje widget pobiera sam po kliknięciu UPDATE. Klucz API jest opcjonalny, zapisany na Twoim komputerze w postaci zaszyfrowanej przez Windows i wysyłany tylko do Roblox; najlepiej utwórz klucz tylko do odczytu analityki jednej gry. Projekt nie jest powiązany z Roblox Corporation.

## License

MIT, see [LICENSE](LICENSE). The bundled WebView2 SDK files are © Microsoft and covered by their own license.
