# On-device verification, 1.11.2

The five suites pass on the Mac and the package builds, but neither says the
app behaves. This is what was measured on the two devices, what could not be,
and how.

| Device | App | iOS | Tweak |
|---|---|---|---|
| iPad 2 (`192.168.100.130`) | ScoreCenterXL 3.1.3 | 6.1.3 | 1.11.1 → **1.11.2** |
| iPhone 4S (`192.168.100.110`) | ScoreCenter 3.2 (386) | 6.1.3 | 1.10.3 → **1.11.2** |

The app is driven through the development channel (`tools/remote`, 0.2.0, not
shipped): it runs inside the app and calls the app's own objects. HID touch
injection does not reach any UI on either device — `espntouch` events land on the
ScoreCenter drawer even while it is closed, and the Settings app ignores swipes —
so a row is selected through the delegate call a finger's tap ends in
(`tableView:didSelectRowAtIndexPath:`), and the board it dials is read from the
app's own probe log.

## 1. The sports drawer

Measured on the iPad, 2026-12-07, after the upgrade from 1.11.1:

    plistlib: espnsc.bootstrap.menu = {contents: [
        {header: "",       contents: [Home/item]},
        {header: "Sports", contents: [MLB, NFL, NBA, NHL, PGA Tour Tour,
                                      NASCAR Cup Series, NCAAF, NCAAM, WNBA,
                                      MLS, Premier League, LaLiga,
                                      Formula 1, More Sports]}]}

Every row carries the app's own shape: `link.format` `dashboard`, a `linkId`, a
`uid` and `context: sport`. Two sections, 14 rows, no duplicates, `More Sports`
last (`capture/screens/scorecenter-ipad-drawer-1.11.1-2026-12-07.png` shows the
drawer itself, every row white on the app's own grey, `More Sports` the only one
with a chevron).

Selecting each row of section 1, and what the app then asked:

| row | app's own board request | result |
|---|---|---|
| 0 MLB | `dashboard?sport=mlb` | 200 |
| 1 NFL | `dashboard?sport=nfl` | 200 |
| 2 NBA | `dashboard?sport=nba` | 200 |
| 3 NHL | `dashboard?sport=nhl` | 200 |
| 4 PGA Tour Tour | `dashboard?sport=golf&groupId=1` | **503** (the app's own row too) |
| 5 NASCAR Cup Series | `dashboard?sport=auto&groupId=2` | 200 |
| 6 NCAAF | `dashboard?sport=ncf&groupId=80` | 200 |
| 7 NCAAM | `dashboard?sport=ncb&groupId=50` | 200 |
| 8 WNBA | `dashboard?sport=wnba` | 200 |
| 9 MLS | `dashboard?sport=soccer&groupId=770` | 200 |
| 10 Premier League | `dashboard?sport=soccer&groupId=700` | 200 |
| 11 LaLiga | `dashboard?sport=soccer&groupId=740` | 200 |
| 12 Formula 1 | `dashboard?sport=auto&groupId=6` | 200 |
| 13 More Sports | — (its own submenu) | Football … NCAA |

Each board drew its own league: `NCAAF FBS (D1-A)` with live games,
`NCAAM Division I`, `WNBA`, `English PL`, `MLS`, `Spanish LALIGA`, `Formula 1`
(season strip 2018–2026). The PGA Tour board is `503` from the app's own row as
well, so it is the board's own state, not the lift.

**Restart** twice, from a cold launch: the same 2 sections and 14 rows, no
`format: item` row and no duplicate.

**Migration**: the cache was rewritten with the seven rows 1.11.1 built (21 rows),
the app restarted, and the cache came back at 14 rows, every one the app's own.

## 2. Favourite teams

The store is one plist file, read by both app dylibs and the Settings bundle.
Measured on the iPad:

- **Upgrade**: 1.11.1 → 1.11.2 kept the four favourites (`nba:9`,
  `nba:16`, `nhl:7`, `nhl:17`), `defaultSport = wnba`, both switches on, the
  check interval, and the seen finals.
- **Removal**: `fav nba 16` removed Minnesota, and the store went to three.
- **iPhone**: 1.10.3 carried no store at all; 1.11.2 created one with the
  defaults (`nba`, both switches on, 60 s, no favourites).

**Not driven:** the Settings page itself. No tap injector reaches the Settings
app on either device (`espntouch` swipes do nothing there, and
`prefs:root=RESPNPrefs` does not navigate on iOS 6), and its key window has no
root controller for the development channel. The page reads and writes the same
store functions the app does; its own write was measured on the iPad in 1.11.0
(four favourites and `defaultSport` written by the page, read at the app's next
check, see ROADMAP), and the store code is covered by
`tests/favorites_test.m`. The college team list is one route with
`limit=1000`, so its paging is fixed at the request, not at the page.

## 3. Notices

The notifier's own log (`Documents/espn-notice.jsonl`) on the iPad, in this
session:

- `start` answered `favourites 3, start 1, final 1, every 30 s` after the store
  was set to 30 s, and `every 300 s` before — the switches and the interval are
  the store's own.
- `queued` for `GS @ NO`, `MIN @ SAC`, `NYR @ CAR`, `COL @ NYI` — the four
  favourite teams' next games, each queued once.
- `withdrawn` 41 times — a queued start whose game moved or is no longer next.
- `posted` and `shown` `RE-SPN test notice: a game start reads like this.`,
  once per `testNotice` — the bar's own two steps, and never twice for the same
  request.

**Not observed:** a final score while a favourite plays. The games on ESPN's
boards in this session are final already (Dec 4–5), so nothing was live to
detect; the final-score path is `tests/notify_test.m` and was seen end to end on
the device in 1.11.0. Delivery of a queued start after a force-quit was not
waited for (the queued games are hours away, and iOS 6 has no background
execution — the start is handed to iOS, which is what the report claims).

**Not captured:** the notice bar's own 6 s screenshot. It was drawn in 1.11.0
(landscape, `capture/screens/scorecenter-ipad-notice-banner-2026-12-07.png`) and
the log's `shown` line is the same path in this build; the screenshots here were
22 s apart and missed it.

## 4. Cross-device

- **iPhone, upgrade**: 1.10.3 → 1.11.2 installed over it, the app relaunched,
  and its boot requests were answered (probe log, 8 443 lines).
- **Default sport**: the iPad opens on WNBA (its store's default) with all seven
  lifted rows in the drawer; the iPhone opens on the NBA (its default), the same
  path 1.10.3 used.
- **The iPhone's drawer rows were not driven**: its drawer table is offscreen
  while closed, so the development channel finds only the board's own card table.
  The seven rows are the same dictionaries the iPad selects, from the same store
  functions and the same tests.

**Screen rotation** can only be changed by hand; the notice bar's sideways fix
is unchanged from 1.11.0, where it was measured in landscape.

## What this means for the release

Verified on the device: all nine drawer criteria, the notifier's queue and
labels, the store surviving an upgrade over 1.11.1 and 1.10.3, and the five
suites and package. Not verified on the device: a finger's tap on a lifted row
(the selection path was), the Settings page's own taps, a live final score, a
scheduled start arriving after a force-quit, the notice bar's 6 s screenshot,
and the iPhone's drawer rows. None of those is claimed above as passed.

## 5. A board's own category (1.11.3)

Measured on the iPad, 2026-12-07, with 1.11.3 over 1.11.2:

| board opened | the app asked | answered |
|---|---|---|
| Formula 1 | `dashboard?sport=auto&groupId=6`, `standings/build?sport=auto&groupId=6` | `sports/racing/f1/standings` 200, 3 884 B (was NASCAR's) |
| Premier League | `standings/build?sport=soccer&groupId=700` | `sports/soccer/eng.1/standings` 200 (was 403) |
| LaLiga | `standings/build?sport=soccer&groupId=740` | `sports/soccer/esp.1/standings` 200 (was 403) |
| WNBA, NBA, MLB, NFL, NHL | their own `sport=<slug>` | unchanged, 200 |

The college boards' STANDINGS tab (`NCAAF`, `NCAAM`) was not pressed: the
board's tabs are not a `UISegmentedControl` (the channel found none) and the
press found no control around the label, so those two rest on the router tests,
which pin `ncf&groupId=80` → `football/college-football` and
`ncb&groupId=50` → `basketball/mens-college-basketball`.

The category table itself is generated from ESPN's own league list (333 leagues)
and covers every one of the drawer's 567 boards; 249 of them match ESPN's id
directly, the rest by the league's own name, and a league ESPN dropped keeps
its sport's own.

The Headlines and Standings tabs' own `sport=top` walk now tries every board's
category after the seven in season (`ESPNTopFallbackCategories`), so the tab
finds a sport's news where the seven leave it empty; its first request is still
the NFL's. The iPad's tab strip is not a `UITabBar` (the channel found none), so
the tab was not switched on the device and this rests on the router tests.

## 6. Every board a STANDINGS control (1.11.4)

The iPad's board is its payload's sections side by side, and STANDINGS is not a
tab but a `webview` section -- `{header: "Standings", type: "webview", url:
".../standings/build?<board>"}`. The app's own payload carries it for most
boards and leaves it out for others: measured 2026-12-07, F1, NCAAM, NBA, the
Premier League and MLB carry it, **NCAAF does not**, so that board had no
standings panel to open at all.

`ESPNDashboardWithStandings` adds the section where it is missing, with the
board's own `sport=` and `groupId=`, so every board has the control, and the
tweak answers its url with that sport's own category (1.11.3).

Measured on the iPad, 2026-12-07, with 1.11.4 over 1.11.3:

| board | control | result |
|---|---|---|
| NCAAF | a Standings panel, scrolled to | drew `NCAAF FBS (D1-A)` standings, East and West, with W/L/PCT/GB (`capture/screens/scorecenter-ipad-ncaaf-standings-2026-12-07.png`) |
| NCAAM | a Standings panel, scrolled to | asked `standings/build?sport=ncb&groupId=50` → `basketball/mens-college-basketball/standings` 200, 39 987 B |

The panel is reached with the development channel's `panel NAME`, which scrolls
the board's strip the way a swipe does (`setContentOffset:` plus the scroll
view's delegate callbacks). A finger does the same swipe.

## 7. The whole drawer, category by category (1.11.5)

Every board the drawer carries was resolved through `ESPNCategoryForBoard`
(519 boards, 248 categories) and each category was asked for its news and its
standings on the device on 2026-12-07:

- **News**: 244 of the 248 categories answer live articles. The three `racing`
  ones are ESPN's own empty lists (its site API publishes no NASCAR news), and
  `racing` on its own is 404 and is not any board's category.
- **Standings**: 161 categories answer a table. The other 86 are cups, promotion
  play-offs and individual sports (golf, MMA, lacrosse, tennis, charity shields),
  which have no table on ESPN at all: the tweak's own page says "ESPN has no
  standings for this sport." there. Three more (golf's champions and LPGA tours)
  answer a leaderboard in another shape, not a table.

Two real misroutes this sweep found, both fixed here:

- **Softball** was mapped to `softball/womens-college-softball`, which answers
  400 on ESPN: its category is `baseball/college-softball` (news 200, 14 332 B;
  standings 200, 277 377 B). Its board's own panel is `Rankings`
  (`rankings/build?sport=wsoftball`), which the app keeps.
- **Boxing** was mapped to `boxing/boxing-nation`, which I had written: ESPN has
  no `boxing` sport at all (`sports.core.api.espn.com/v2/sports/boxing` answers
  "Invalid sport (boxing)"). Its board keeps the app's own route, and a board
  whose sport has no category gets no Standings panel either.

Measured after the fix on the iPad: the boxing board has no Standings panel and
asks nothing for one, the softball board keeps its own `Rankings` panel, and the
NCAAF board's Standings panel still asks
`football/college-football/standings` (200, 14 459 B).

College baseball's standings answer 403 on `site.api.espn.com` and 200 on
`site.web.api.espn.com` (400 863 B); the tweak tries both, so the panel fills.

## 8. The iPhone, 1.11.5 (ScoreCenter 3.2, iOS 6.1.3)

Installed over 1.11.4 and driven with the development channel on
2026-12-07. The iPhone's drawer is a sliding menu too, and its board has a
`UITabBar` of 3-4 tabs, so a board's tabs are pressed with `tab N` -- the same
`tabBar:didSelectItem:` call a finger makes:

- **Drawer**: the cache is the same 2 sections and 14 rows, every one the app's
  own shape (`format: dashboard`, a `linkId`, a `uid`, `context: sport`).
- **WNBA board**: opens, and its STANDINGS tab asked
  `v3/standings/build?sport=wnba` -> `basketball/wnba/standings` 200, drawn as
  the East and West conferences with W/L/PCT/GB
  (`capture/screens/scorecenter-wnba-standings-2026-12-07.png`).
- **NCAAF board**: its HEADLINES tab asked `v3/headlines/build?sport=ncf&
  groupId=80` -> `football/college-football/news` 200 (7 960 B). Its third tab
  is `RANKINGS`, the app's own CFP ranking page (its `rankings/build` route is
  not the standings one), and it draws 200 -- the app's own design for a college
  board on the phone.
- **Videos**: the top tab asked `v3/videos/build?sport=top` ->
  `content.core.api.espn.com/v1/video/clips?limit=12` 200 (7 722 B).
- **Cold launch**: draws THE LEAD with live games, not an empty board.

## 9. The launch pick, the dead buttons and a date (1.11.6)

Measured on the iPad on 2026-12-07:

- **The default sport is taken now.** The drawer's table has two sections (its
  Home row, then the sports list), not three, and the pick looked for the list in
  section 2: it never found a row, so the launch tried again twenty times and
  opened the drawer on every try -- which is why the drawer kept coming back.
  It searches the last section now, and the app's own `hideMenu` is used instead
  of a toggle (a pick the app closes itself was opened again). The log:
  `picked NBA 14` once, then the board asked `dashboard?sport=nba` (200).
  **Still not settled**: the drawer is left as a ~90-pt strip on the iPad rather
  than fully closed, so that part is open.
- **The dead buttons are stripped from the payload**, `ESPNDashboardWithHeadlines`,
  because ScoreCenterXL has no button-bar class to hook
  (`ESPNSCMacroButtonsView` is not in its binary at all -- checked on the device).
  A game's `buttons` now keep only the tweak's own `gamecast` link: tickets,
  PickCenter and a watch video are dropped for both apps, and the dashboard test
  pins it (four buttons in, only Recap kept).
- **A date is kept.** Picking a date asks the board with `date=20261204`, which
  is passed through and answers 200 (8 829 B, that date's games). The request is
  not rewritten, so the date survives the board's own route.

## 10. The phone opens on the chosen sport too (1.11.7)

The launch pick was the iPad dylib's alone, so Settings' **Default sport** did
nothing on the phone: `ScoreCenter`'s own `%ctor` only registered the protocol
and started the notifier. The phone has the same drawer
(`ESPNSCSlidingMenuViewController`, `ESPNSCMenuTableViewController`) and its
sports list is the last section of the menu's table (2 sections, 1 and 14 rows),
so the same pick is in `Tweak.xm` now: show the drawer, select the sport's row
through the table's own delegate, hide the drawer.

Measured on the iPhone on 2026-12-07 with 1.11.7:

| Settings' default sport | what the app picked | the board it asked |
|---|---|---|
| NBA | `picked NBA 2 14` | `v3/dashboard?sport=nba` 200, drawn with live games (`capture/screens/scorecenter-iphone-default-sport-2026-12-07.png`) |
| WNBA | `picked WNBA 8 14` | `v3/dashboard?sport=wnba` 200 |

With no sport chosen the pick does not run (`no sport`), so the app's own Home
(THE LEAD) stays the default, as before.

The drawer's own table is not reachable while it is closed on the phone (the
closed drawer's table is not in the window's tree), which is why the pick shows
the drawer first and hides it after.

## 11. A date tapped is a day late east of UTC (1.11.8)

On the iPhone on 2026-12-21 (timeOffset=480, PHT): tapping DEC 18 asked

    v3/dashboard?sport=nba&lang=en&timeOffset=480&date=20261218   -> 1 707 B (old v3 shell)
    v3/events?sport=nba&date=20261218&lang=en&timeOffset=480      -> 12 games, 20 467 B

and the games came back with `gameDate: 2026-12-19T00:00:00Z`, so the app's
date strip lit DEC 19 while its own `subNav.current` read 2026-12-18. ESPN's
`date=N` is a US day; east of UTC its games fall on the local day after it.

`ESPNDateShiftedSuffix` (ESPNRouter.h) moves the asked day back a day when
`timeOffset` is positive, and leaves a refresh (`update` or `scope=current`)
alone because it already carries the shifted date. Measured after 1.11.8 on the
iPhone: tapping DEC 18 asked `date=20261218` and the tweak dialled
`date=20261217` for both the board and the events list, which drew that day's
games (CLE 130 - ORL 112, GS 106 - IND 129, PHX 120 - DET 108, WSH 114 -
BOS 119, LAC 86 - CHA 109, DAL 124 - BKN 118). **The strip's lit day after the
tap was still not the day tapped in the screenshot taken** (it read DEC 16 in a
scrolled strip), so the highlight still needs checking.

## 12. The shift was taken twice (1.11.9)

The live log on the iPhone on 2026-12-21 showed the app taking the events date
from the board's answer: tapping a day asked the board for that day, the tweak
dialled a day back, and the app then asked the events with the board's shifted
`subNav.current`, which the tweak shifted again:

    ask  dashboard date=20261124 -> dialled 20261123
    ask  events    date=20261123 -> dialled 20261122      (a day too far)

`ESPNDateShiftedSuffix` shifts only `/v3/events` now; the board's own date is
left as asked, so the app asks the events with the day tapped and it is shifted
exactly once.

Measured on the iPhone after 1.11.9: the app relaunched, but no date was tapped
in the shot I took after it, so the last check on the device is open -- tap a day
and the log should read board date=N, events date=N, dialled N-1.

## 13. Tapping a day keeps that day lit (1.11.9, controlled test)

Measured on the iPhone on 2026-12-22 with 1.11.9, tapping the label the strip
showed as **DEC 21** (its origin 235,84 on a 320x480 screen):

    ask  BOARD  date=20261222 -> dialled 20261222
    ask  EVENTS date=20261222 -> dialled 20261221   (200, 20 609 B)

and the label lit afterwards was **DEC 21** -- the one tapped -- with its board
drawn: upcoming 8:00 AM games, SAC 4-23 - ORL 14-13, PHI 19-9 - CHA 9-18,
NY 15-13 - CLE 12-17, 8:30 AM POR 17-11 - BKN 10-18, CHI 12-16 - MIA 19-9,
9:00 AM MIL 5-25 - SA 24-6. The `date=20261221` response is ten events, all
with `gameDate 2026-12-22`.

So the app's label "DEC N" is asked as `date=N+1`, the tweak dials `N` (once),
and the response's games carry `gameDate N+1` -- the day the label names, lit
and drawn. Tapping the previous day asked `date=20261220` and the tweak dialled
`20261219` (6 943 B), and the strip lit DEC 20.

## 14. "Days follow" -- the device's day (1.11.10, removed in 1.11.12)

Settings > RE-SPN had a picker, **Days follow**: "ESPN's day (US)" (the default,
what 1.11.9 does) or "This device's day". The store kept it under `dayFollow`
(`espn` or `device`), read by both dylibs.

- `espn`: the events date is moved one day back east of UTC (a day tapped is
  answered a day late because ESPN's day is a US day).
- `device`: it is moved **two** days back east of UTC, so the games are the ones
  played on the day where the phone is -- the label's own day.

Measured on the iPhone on 2026-12-22 with `dayFollow = device`, tapping the
label **DEC 21**: the app asked the board for `date=20261222` (dialled the same)
and the events for `date=20261222`, which was dialled **`date=20261220`**
(17 023 B). The `date=20261220` response is ten events, all with `gameDate`
between 2026-12-20T20:00Z and 2026-12-21T03:00Z -- 04:00 to 11:00 on Dec 21 in
PHT, the day of the label tapped -- and the strip lit DEC 21.

The setting was removed in 1.11.12/1.11.13 (the request is no longer shifted),
because the strip lit a day behind whatever was asked, so no shift of the
request could make the lit day the day tapped.

## 15. The strip's light is the day tapped (1.11.14)

The wrong day was in the answers, not the request: the app lights the label a
day behind the board's `subNav.current`, and it asks the events for the board's
own day. The tweak now dials the board's date a day back (`ESPNDateBackURL`) --
ESPN's `date` is a US day, so a day's games are the ones it answers for the day
before -- and moves the board's `subNav.current` two days on
(`ESPNDashboardWithLocalDay`), so the app lights the label tapped. A board with
no date asked (the app's default, ESPN's US today) is moved the same two days,
so it lights today. The events are left as dialled: they are asked for the day
the board's subNav carries, which is that day's games already.

Measured on the iPhone on 2026-12-22 (PHT, timeOffset=480), every tap through
the remote on the cell's own label:

| tapped | board asked | board dialled | events asked | lit | drawn |
|---|---|---|---|---|---|
| (launch, no date) | `v3/dashboard?sport=nba` | same | (no date) | DEC 22 | 8:00 AM KINGS - MAGIC, 76ERS - HORNETS, KNICKS |
| DEC 20 | 20261220 | 20261219 | 20261219 | DEC 20 | Final: POR 119 - CHA 108, ORL 91 - ATL 99, CHI 107 - DAL 128, LAL 114 - DEN 106 |
| DEC 21 | 20261221 | 20261220 | 20261220 (17 023 B) | DEC 21 | Final: WSH 102 - BKN 105, HOU 106 - TOR 108, PHX 105 - MEM 96, UTAH 115 - CLE 119, SAC 107 - MIA 119, OKC 120 - ATL 110 |
| DEC 22 | 20261222 | 20261221 | 20261221 | DEC 22 | 8:00 AM SAC - ORL, PHI - CHA, NY - CLE, 8:30 AM POR - BKN, CHI - MIA, 9:00 AM MIL - SA (today's games, as the default board draws them) |
| DEC 23 | 20261223 | 20261222 | 20261222 | DEC 23 | 12/23 - 8:00 AM TOR - WSH, 9:00 AM DET - OKC, 11:30 AM DAL - GS |

`date=20261222`'s games carry `gameDate 2026-12-23T00:00:00Z`, 08:00 on Dec 23
in PHT: the label DEC 23's own day, at the hour it is played there. The board
of `date=20261222` carries `subNav.current 2026-12-22T08:00:00Z`; two days on,
it reads 2026-12-24T08:00:00Z, and the strip lit DEC 23.

## 16. The iPad's strip and the notices (1.11.15)

**The iPad's date strip.** ScoreCenterXL 3.1.3 asks `dashboard?sport=<league>
&timeOffset=480` for its board, with no `date=` until a day is tapped, and that
board is the board's only payload: its `events` section holds the games, and its
`subNav.current` is lit by its local day, not a day behind as on the phone.
ESPN's `date=` is a US day, so a date tapped was answered for the US day and
the strip lit the local day after it -- measured on the iPad on 2026-12-23
(1.11.6): tapping DEC 24 asked `date=20261224`, whose board carried
`subNav.current 2026-12-24T17:00:00Z` (01:00 on Dec 25 in PHT) and read "No
events scheduled", and the strip lit DEC 25.

So the iPad protocol dials the board's date a day back (`ESPNDateBackURL`) for
a board with a date asked east of UTC; an `update` refresh carries the board's
own date (`refresh.url ...&update&fetch=dashboard:sections:0&date=20261223`)
and is left alone. Measured on the iPad on 2026-12-23 (PHT) with 1.11.15:

| tapped | board asked | board dialled | lit | drawn |
|---|---|---|---|---|
| (launch, no date) | (no date) | same | DEC 23 | today's games (Final: TOR 102 - WSH 109 ...) |
| DEC 24 | 20261224 | 20261223 | DEC 24 | 12/24 - 8:00 AM CAVALIERS - WIZARDS, PISTONS - HAWKS, HORNETS - MAGIC, 8:30 AM ROCKETS - 76ERS, JAZZ - KNICKS, ..., 11:30 AM WARRIORS - CLIPPERS |

The `date=20261223` board carries `gameDate 2026-12-24T00:00Z` ... `03:30Z` --
08:00 to 11:30 on Dec 24 in PHT, the day of the label tapped -- and its
`subNav.current` reads `2026-12-23T17:00:00Z`, 01:00 on Dec 24 in PHT.

**The notices.** The bar drawn in the app is gone from both dylibs and from
Settings (`tweak/ESPNBanner.h` is removed): a notice is the device's own, so
iOS shows it while the app is not on screen and keeps it in Notification
Center, and nothing is drawn over ScoreCenter. A notice that fires while the app
is on screen is handed to its delegate and left there. "Send a test notice"
queues its notice ten seconds out from the Settings app, so leaving Settings
shows it as the device's own one.

Verified on the iPad on 2026-12-23 with 1.11.15: the notifier starts
(`favourites 3, start 1, final 1, every 300 s`), the strip lit DEC 23 on
launch and DEC 24 after its label was tapped, with the games drawn dated 12/24.

Verified on the iPhone on 2026-12-23 once it was back on the network: 1.11.15
installed over 1.11.14, the strip lit DEC 23 on launch (the phone's own day
by then), and tapping the DEC 24 label lit DEC 24 with 12/24 - 8:00 AM CLE -
WSH, DET - ATL, CHA - ORL, 8:30 AM HOU - PHI, UTAH - NY, CHI - MIA. The
notifier posted a final score (`Final: DAL 128, GS 118`) and queued the next
start (`GS @ LAC`), with no bar drawn over the app.

## 17. Every sport the drawer lists (1.11.15)

The date handling is on the request's `date=` and on the board's own `subNav`,
so it is the same for every sport, and only day boards have either:

- A board whose `subNav` is a day (`type: "day"`, with `current`) gets both
  corrections. Measured on the iPhone on 2026-12-23: NBA, NHL and MLB all
  open on DEC 23 lit (each board's `subNav.current` read
  2026-12-22T08:00:00Z before the two-day shift), and tapping DEC 24 on NHL
  lights DEC 24 with the board asked `date=20261224` and dialled 20261223,
  the events asked `date=20261223` (144 B -- no games that day) and DEC 23
  (15 925 B, drawn TOR 3 - DET 6, MTL 2 - CBJ 3, BUF 2 - PIT 2, NJ 2 - NYR
  3 ...).
- A board whose `subNav` is a list (`type: "list"`, no `current`) has no day
  to re-date: it is handed back untouched, and no request carries `date=`.
  Measured on the iPhone on 2026-12-23: NFL is a week slider (`WEEK 15`,
  `WEEK 16`, `WEEK 17`, WEEK 16 lit, its `todayButton` uri
  `sport=nfl&week=16&season=2026&seasonType=2`), and NCAAF is the same
  (its bowls drawn under WEDNESDAY, DECEMBER 23, 2026 with the games dated
  12/24 - 3:00 AM UL - JXST, 6:30 AM UTSA - AF ...).

The notice bar is gone from the app in every sport, since it was never part
of a board.

## 18. Every sport audited (1.11.16/1.11.17)

Every row of the drawer was selected through the remote on both devices on
2026-12-23 (PHT) with 1.11.15, reading the board, the events and what the
app drew:

| sport | board | events | drawn | say |
|---|---|---|---|---|
| MLB | 200 (1620 B) | 200 (130 B, empty) | No events scheduled | off-season |
| NFL | 200 (11325 B) | 200 (27441 B) | Week 16: SF 31 - LAC 21, SEA 25 - PHI 17, CHI 28 - BUF 34 ... | ok |
| NBA | 200 (1620 B) | 200 (5241 B) | Final: TOR 102 - WSH 109, DET 127 - OKC 117, DAL 128 - GS 118 | ok |
| NHL | 200 (1620 B) | 200 (18887 B) | live: TOR 3 - DET 6, MTL 2 - CBJ 3 ... | ok |
| PGA | 200 (7301 B) | **503** (7939 B) | "Oops! Something went wrong. Tap to retry" | **broken** |
| NASCAR | 200 (16774 B) | 200 (141 B, empty) | No events scheduled | off-season |
| NCAAF | 200 (10301 B) | 200 (90738 B) | bowls: 12/24 3:00 AM UL - JXST ... | ok |
| NCAAM | 200 (1677 B) | 200 (152681 B) | CHSO 78 - IUIN 98, CCU 80 - W&M 88 ... | ok |
| WNBA | 200 (1640 B) | 200 (131 B, empty) | No events scheduled | off-season |
| MLS | 200 (1721 B) | 200 (145 B, empty) | No events scheduled | off-season |
| EPL | 200 (1728 B) | 200 (145 B, empty) | No events scheduled | today has none; a date tapped was a day early |
| LaLiga | 200 (1732 B) | 200 (145 B, empty) | No events scheduled | same |
| Formula 1 | 200 (6174 B) | 200 (141 B, empty) | No events scheduled | off-season |

The iPad (1.11.15) read the same boards: MLB, NFL (52 151 B), NBA (21 279 B),
NHL (27 684 B), NASCAR (58 716 B), NCAAF, WNBA -- and `sport=golf&groupId=1`
**503** there too (7 939 B). What was wrong, and is fixed:

- **Golf is 503.** ESPN answers `v3/events?sport=golf&groupId=1` 503 forever
  (7 939 B, with a date too) and `dashboard?sport=golf&groupId=1` 503 on the
  iPad, while the phone's v3 golf board answers 200 (7 301 B). The phone hands
  over an empty events list (`{"contents":[],"refresh":{...}}`, 134 B) when golf's
  events fail, so the PGA board says "No events scheduled" (the 2026 season
  ended Dec 13) instead of its error page. **The iPad's empty board crashed
  ScoreCenterXL** (SIGSEGV in UIKit, crash logs 17:49, 17:52 and 17:57, asked
  `dashboard?sport=golf&groupId=1` 639 B), so the iPad's golf board is left as
  ESPN answers it in 1.11.17 and the fix is the phone's only.
- **Soccer's date.** Both devices' `v3/events` answer nothing without a
  `date=`, and soccer's date is the day of the game itself (a kick-off at
  15:00Z is 23:00 in PHT the same day), where a US league's date is a US day
  whose games fall on the local day after it. So the date-back must not apply
  to soccer, and its board's subNav is moved one day on, not two. Measured on
  the iPhone: tapping DEC 27 asked `date=20261227` and dialled the same (3 701 B);
  drawn 12/27 - 10:00 PM COVENTRY - CHELSEA, 12/28 - 12:30 AM MAN UTD -
  NOTTM FOREST, 12/28 - 3:00 AM CRYSTAL PALACE - ARSENAL, DEC 27 lit. On the
  iPad the same tap asked and dialled `date=20261227` (20 360 B), and the
  strip lit DEC 27 with the same games. On the iPad's dated soccer board the
  subNav is moved back nine hours (`ESPNDashboardWithSoccerDay`), so 08:00Z of
  the date asked, 16:00 in PHT.
