<p align="center"><img src="assets/icon.png" width="128" alt="RE-SPN icon"></p>

# RE-SPN

RE-SPN makes the old ESPN ScoreCenter app work again on iPhone and iPad.

ESPN shut down the servers that app talks to, so it stopped updating: old
scores, a blank Home, headlines from 2015. RE-SPN answers those requests on the
phone itself, using ESPN's own current data, so the app works as it used to —
and adds the one thing it never had: your favourite teams, with a notice when
their game starts or ends.

Not affiliated with ESPN.

## What works

- **Scores** — Home, the drawer and every sport's board, with team logos. The
  drawer lists every sport RE-SPN handles (the app's own MLB, NFL, NBA, NHL,
  PGA and NASCAR, plus WNBA, NCAAF, NCAAM, MLS, the Premier League, LaLiga and
  Formula 1). The iPad opens on the default sport's board instead of a blank
  panel, and the drawer's Home row opens that board too, where signed out the
  app's Home is a myESPN panel with nothing to draw. On the phone the board
  chosen in Settings is opened the same way. A day tapped in the date strip
  lights that day and lists its games, as they are played where you are, on
  both the iPad and the iPhone; the board the app opens on lights today.
- **Headlines** — ESPN's live news, on both apps, including a Headlines panel
  that refreshes when pulled.
- **Videos** — ESPN's live clips. A tapped clip plays full screen in the
  phone's own player, and the iPad's tiles draw their posters from the live CDN.
- **A game's STATS, RECAP and PREVIEW** — rebuilt from ESPN's own game data.
- **Articles** — a tapped headline opens a clean reader page, not ESPN's website.
- **Standings** — drawn from ESPN's own standings data, on both apps, and on
  every board the drawer opens: the board's Headlines and Standings ask that
  sport's own category, from F1 to the Premier League, and a board whose own
  payload leaves the Standings panel out gets one.
- **Favourite teams** — the teams you follow, saved on the phone. No ESPN
  account and no sign-in. The drawer's dead Favorite Sports bar is removed, and
  the row the app keeps for a sport inside "More Sports" is lifted into the
  drawer, so every sport looks and opens as the app's own rows do.
- **Notices** — one when a favourite team's game starts, and one when a game it
  plays in ends.

## Settings

Settings › RE-SPN. On the iPad it is at the bottom of the Settings sidebar.

- **Favourite Teams** — pick a sport, then the teams you follow.
- **Game start** and **Final score** — the two kinds of notice, each on or off.
- **Check every** — how often the app asks ESPN while you are using it.
- **Default sport** — the board the app opens on, out of every sport the drawer
  lists, on both the iPad and the iPhone. Left unset, the app opens on its own
  Home.
- **Send a test notice** — hands a notice to iOS ten seconds from the tap; leave
  Settings to see it as the phone's own one.

Favourites cover the sports ESPN lists teams for: NFL, NBA, NHL, NCAAF, NCAAM,
WNBA, MLB, MLS, the Premier League and LaLiga. NASCAR and Formula 1 are ranked by
driver, and ESPN's team list does not carry them.

## What the notices are, honestly

- **A game start** is handed to iOS ahead of time, so it still arrives after
  ScoreCenter has been closed. If a game is moved, its queued start moves with
  it, and a game that is no longer next is withdrawn.
- **A final score** is found while the app is open. There is no final score once
  ScoreCenter has been force-quit: iOS 6 does not let an app run in the
  background, and this tweak does not pretend otherwise.
- Notices are the device's own: they are shown by iOS while the app is not on
  screen — the Home screen, another app, the lock screen — and kept in
  Notification Center, and are muted in Settings › Notifications. Nothing is
  drawn over the app: a notice that fires while ScoreCenter is on screen is
  handed to the app and left there.
- Long-pressing a scoreboard tile is not a way to follow a team: the app rebuilds
  its boards on every refresh, so a gesture added there would be lost. Teams are
  managed in Settings.

## Verified on the device

1.11.17 is installed on the iPad 2 and the iPhone 4S, both on iOS 6.1.3, over
every earlier version: the drawer's every sport opens its own board, the date
strip lights the day tapped and lists that day's games, the notices are the
device's own (nothing is drawn over the app), and the favourites, default sport
and switches survive the upgrade. `docs/VERIFICATION.md` says what was measured,
on which device, and what was not.

## Requirements

- A jailbroken device on iOS 6 with Mobile Substrate
- The ESPN ScoreCenter app 3.2 (386) on iPhone, or ScoreCenterXL 3.1.3 on iPad.
  Get either with [Veteris](https://repo.victorlobe.me)
- PreferenceLoader, which lists the Settings page; Cydia installs it with the
  package

Tested on an iPhone 4S and an iPad 2, both on iOS 6.1.3. The package carries two
dylibs: **RE-SPN** for the iPhone app and **RE-SPNPad** for the iPad app, each
loaded only into its own.

## Install

1. In Cydia, add the source `https://kerthmfy.github.io/repo/`.
2. Install **RE-SPN**.
3. Open ScoreCenter.


## AI Disclosure

Roughly 70-80% of this project were AI assisted with my own supervision and carefully reviewing each of its output. If you're against AI-made tweaks/apps then this is not for you. These were just personal projects of mine that i'd love to share with y'all :)
