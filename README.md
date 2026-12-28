<p align="center">
  <img src="hockeynow-iOS-Default-60@3x.png" alt="HockeyNow logo" width="80">
</p>
 
<h1 align="center">HockeyNow</h1>
 
<p align="center"><strong>Live NHL scores, stats and alerts in your Mac menu bar, MacBook notch and floating overlay.</strong></p>
 
<p align="center">
  <a href="https://avdg-apps.github.io/HockeyNow/">Website</a> ·
  <a href="https://github.com/avdg-apps/HockeyNow/releases">Download</a>
</p>
 
 
## Features
 
- **Menu bar, notch and overlay:** keep a live score in view while you work.
- **Alerts:** goals, periods, finals, game day, trades and injuries, set per team.
- **My Team:** next game, playoff race, team leaders, injuries and results.
- **Game details:** lineups, shot map, team form and likely starters.
- **League:** standings, player stats, leaders and the playoff bracket.
- **Picks & Fantasy:** pick winners and pin players.
- **Siri & Shortcuts:** ask about your next game.
 
## Requirements
 
- macOS 15.6 or later
- An internet connection
- A MacBook with a notch for the notch display (if needed)
 
## Installation
 
1. Download the latest `.dmg` from [Releases](https://github.com/avdg-apps/HockeyNow/releases).
2. Open it and drag **HockeyNow** into **Applications**.
3. Open the app.
 
### If macOS blocks the app
 
> [!IMPORTANT]
> I don't have a paid Apple Developer account, so macOS may show a privacy warning the first time.
 
1. Try to open the app, then dismiss the warning.
2. Go to **System Settings > Privacy & Security**.
3. Scroll down and click **Open Anyway**.
 
Or run this in Terminal:
 
```bash
xattr -dr com.apple.quarantine "/Applications/hockeynow.app"
```
 
## Getting started
 
1. Choose your favorite team in Settings.
2. Open **My Team** to follow your club.
3. Pin a game to the menu bar, notch or overlay.
 
## Building from source
 
You will need X-Code 26.
 
```bash
git clone https://github.com/avdg-apps/HockeyNow.git
cd HockeyNow
open hockeynow.xcodeproj
```
 
Select the **hockeynow** scheme and press `Cmd + R`.
 
## Privacy
 
HockeyNow does not collect or track user data. It connects to third-party services to download scores, stats and news.
 
## Disclaimer
 
HockeyNow is an unofficial fan project. It is not affiliated with or endorsed by the NHL, any team, media network or data provider. All names, logos and trademarks belong to their owners.
 
## Contact
 
Questions or bugs: avdgapps@gmail.com

## Notes

This is a project of mine that I developed into a full app. Because of this, I don't have code checkers, interface designers and coders. It's just me. Please expect one or two bugs, but I've done my best to try and make it flawless. Contact me if you want to contribute an idea, suggestion or just a question!
 
