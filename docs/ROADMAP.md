# RE-SPN: roadmap

Based on the device probe log pulled 2026-12-06 (296 lines, ScoreCenter
container `017DC6C9-...`) and live checks of the site API.

## What the log shows

- Videos works. `v3/videos/build?sport=top` answers 200 from www.espn.com
  (2917 B). The items are from 2014 and 2015: the live list is
  `content.core.api.espn.com/v1/video/clips`.
- Headlines works. `v3/headlines/build` answers 200 (7857 B) through the NFL
  news route, on the first and later loads.
- Standings is not requested by the app. The data is alive at
  `site.api.espn.com/apis/v2/sports/basketball/nba/standings` (165 KB), but
  nothing in the log shows the app asking for it.
- Logo timeouts. Four `a.espncdn.com/combiner/i` logo requests ran for about
  25 s and failed with status -1001 (NSURLErrorTimedOut). Those tiles then drew
  without their logos.
- Harmless noise. `api.espn.com/alerts` returns 404 on every launch, and the
  Omniture `w88.m.espn.go.com` beacon returns 404. Neither needs action.

## Done

- Story pages for Headlines, 0.6.4. A tap on an article opened a 2026
  m.espn.com page; `content.core.api.espn.com/v1/sports/news/<id>` returns the
  body as HTML (`story`) with byline, and the tweak renders that through the
  recap layout. Checked on the device on 2026-12-06:
  `capture/screens/scorecenter-story-page-2026-12-06.png`.
- Videos, 0.6.4, refreshing as of 0.6.5. The tab lists the live clips, and a
  tap opens a page the tweak builds with the clip's own HLS playlist. The stream
  plays on the device over plain `http`, the scheme used everywhere else in this
  project; `https` is not checked. The list is never cached by the app, so each
  visit asks again. Verified playing 2026-12-06:
  `capture/screens/scorecenter-video-playing-2026-12-06.png`.

## Probed 2026-12-06

- **STANDINGS is a real fourth tab** (`tab 3`, only present once a sport is
  chosen). It asked `v3/standings/build?sport=nba`, which answered `200` with
  **HTML, 13 048 B** — a page that said *Sign In*. Done in 0.8.0: the data is
  `site.api.espn.com/apis/v2/sports/basketball/nba/standings`, two conferences
  of fifteen teams, each with `team` and `stats[]` (`wins`, `losses`,
  `winPercent`, `gamesBehind`), drawn as a table per conference.
- **The dead ad slot is gone**, 0.8.0, filled since 0.8.1. A bare 320×50 `UIView`
  sat between the board and the tab bar for an ad that never loads, and drew as a
  black cut-out. Hiding it alone left a flat grey band where the board's hatch
  should be: the app resets the board's frame on every layout, so the slot is now
  filled on each layout (`viewDidLayoutSubviews`), and the board's hatch reaches
  the tab bar. Found by frame, so it holds whatever the sport.
- **PREVIEW was a mislabelled recap** until 0.7.1: it asks the same gamecast URL
  as RECAP, with no `gcSection`, so the two are told apart by the payload's
  `status.type.state` (`pre` = preview). The `article` of a scheduled game has
  no `recap` key at all, only `story` (3 030 B for BOS @ DET).
- **Logos still time out.** On 2026-12-06 two `a.espncdn.com/combiner` requests
  answered `-1001` (`det.png`, `atl.png`) while the same file loaded from another
  edge milliseconds earlier. Those tiles draw without a logo.
- **Dead weight, and invisible.** The STANDINGS tab's sign-in wall
  (`ESPNSCSignInMessageView` plus a *Sign In* button) can never work: there is no
  ESPN account to have. The app also carries zero-size views that can never be
  touched — a `UIButton` and `UIButtonLabel` at 0×0 in the navigation bar and in
  the date strip, and an `ESPNSCEventsSectionHeaderCell` four points tall whose
  label and button are both 0×0. Its reused date cells sit parked at y ≈ 589 000,
  which is normal recycling, not weight. This tweak has no dead code of its own:
  it compiles clean with `-Wunused-function`.
- **Harmless noise**, already left alone: Crittercism's `ios_v3/crash` (`-1003`),
  the Facebook SDK (`400`), `api.espn.com/alerts` (`404`), and the Omniture
  beacon (`404`).

## Settings

Since 0.8.3 the package installs a Settings entry (`RESPNPrefs`, under
`/Library/PreferenceBundles`, listed by PreferenceLoader). Until 1.10.3 it had
nothing to switch: the page showed the mark, the version and the
acknowledgement. Since 1.11.0 it is the settings page: favourite teams, the two
notices, the check interval, the iPad's board and a test notice. Built as UG
Revived's page is, a `PSListController` with a header view and groups.

## Favourite teams and notices, 1.11.0

- **The store.** Favourites, the two switches, the check interval and the iPad's
  board are one plist, `dev.kerthmfy.respn.plist`. It is not a shared
  preferences domain: measured on the iPad on 2026-12-07, a value written to
  `/var/mobile/Library/Preferences` was read as unset by the app (its
  CFPreferences land in its own container), and the same file in
  `/var/mobile/Applications/<uuid>/Library/Preferences` was read at once. Both
  places are written and the newest copy is read, so the sandboxed app and the
  Settings bundle see each other either way. The app's own preferences
  (`com.espn.ScoreCenterXL.plist`) are left alone.
- **The team lists.**
  `site.web.api.espn.com/apis/site/v2/sports/<sport>/teams` answers 200: NBA 30
  teams (134 851 B), NCAAM 365 (1 484 842 B), NCAAF 763 (1 313 510 B). Without
  `limit` the college lists stop at 50 of their teams, so `?limit=1000` is
  always sent. Racing lists no teams at all
  (`racing/nascar-premier/teams` answers 302 with a 302 B body), so NASCAR and
  Formula 1 are not offered: they are ranked by driver.
- **The alerts** are the device's own local notifications. A game start is
  queued ahead of time from the team's `nextEvent`, so it arrives with the app
  closed, and it is withdrawn and queued again when the game moves; a final
  score is posted by a check while the app runs, from the scoreboard's
  `status.type.state` going `post`. A game is announced once, by `kind:event`
  in the store, and that record is pruned after a week. Measured on the iPad on
  2026-12-07: an NBA favourite produced one final notice ("Final: PHX 110, HOU
  121") and one queued start ("HOU @ LAC", 2026-12-11T03:30Z), and two later
  checks posted nothing.
- **A notice while the app is open** is handed to the app delegate by iOS rather
  than drawn, so the delegate's delivery method is taken over and the notice is
  drawn as a bar under the status bar. Measured on the iPad: the bar drew
  "Final: PHX 110, HOU 121" over the board, and the status bar stayed readable.
- **The scoreboard is not a place to follow a team.** The iPhone's tiles are
  native cells the app rebuilds on every refresh, and neither dylib hooks their
  class; the iPad's panels are rebuilt on every layout, which is why
  `PadFitBoard` installs itself again on each request. A gesture put on a tile
  would not survive, so favourites live in Settings, and the iPad's board pick
  now reads the default sport from there.
- **The Settings page** is four groups: favourite teams with their count, the
  two switches and the check interval with a test notice, the iPad's default
  board, and the acknowledgement. Measured on the iPad on 2026-12-07: the mark,
  the version and the credit are unchanged, and the page reads the store the app
  wrote (its footer said "1 favourite team" with only the app's container file
  present). The Settings side's *writes* were not exercised: the iPad's touch
  injector does not move the screen (checked again), so no row was tapped. The
  write path is the same store code the tests cover, and it writes the shared
  file the app is measured to read.

## The drawer is the app's own cache, 1.11.1

- **The drawer never asked.** Its menu is not fetched on every launch: the app
  keeps the payload it last read in its own preferences, under
  `espnsc.bootstrap.menu` in `com.espn.ScoreCenterXL.plist` (measured on the
  iPad on 2026-12-07: no `main` request at all in the probe log, and the cached
  copy carried the drawer's seven rows). Rewriting the payload on the wire
  therefore never reached the drawer, which is why the added sports rows were
  never drawn.
- **The cached menu is rewritten at load**, before the app draws it, with the
  same two builders a payload gets (the cached value is wrapped as the
  payload's `menu` and unwrapped after them). Measured on the iPad on
  2026-12-07: its Sports section carried the app's own six rows, then the
  seven it lifted out of "More Sports", with that row still last
  (`capture/screens/scorecenter-ipad-drawer-1.11.1-2026-12-07.png`).
- **The app's own rows** are `item` rows whose `link` is `{deleteUri: "",
  type: "internal", defaultFormat: "", linkId: "<sport>-<group>", format:
  "dashboard", uri: "sport=<…>"}`, with a `uid` and `context: "sport"`, and its
  last row is a `group` row ("More Sports") that opens the Add Sport editor.
  Its NASCAR row links `sport=auto&groupId=2` and its golf row
  `sport=golf&groupId=1`.
- **The sports the section does not list are its own rows** one tap deeper:
  inside "More Sports" the app carries the WNBA (`sport=wnba`, `uid` 59), the
  college boards (`sport=ncf&groupId=80`, `sport=ncb&groupId=50`), MLS, the
  Premier League, LaLiga and Formula 1. The row is lifted into the section as
  the app built it and only renamed (`English PL` → `Premier League`), so it
  looks like the others and a tap opens the board the app opens from there.
  The rows 1.11.1 built itself were missing `format`, `linkId`, `uid` and
  `context` (their `format` was `item`), so they neither opened nor drew as a
  sport: reported on the iPad on 2026-12-07, and measured back in the cache.
- **The default sport now opens the app.** It did not before: the pick fell
  back to the NBA's row when the sport had none (the WNBA had no row at all),
  and the board the protocol had already dialled was replaced by the NBA's.
  Measured on the iPad on 2026-12-07 with the default set to the WNBA: the
  drawer's WNBA row was taken (row 8 of 14), the app asked
  `dashboard?sport=wnba` and no NBA board, and the WNBA board drew with
  "No events scheduled" (`capture/screens/scorecenter-ipad-wnba-2026-12-07.png`).
  A sport the drawer still does not list is left alone rather than pushed to
  the NBA row.
- **The Settings page does write.** Measured on the iPad on 2026-12-07: the
  store carried `defaultSport = wnba` and its four favourites (two NBA, two
  NHL) written by the page, and the app read them at its next check (the log's
  `start` line said `favourites 4, start 1, final 1, every 300 s`).
- **The Favorite Sports bar is gone.** Its rows were personalization links,
  which the app only answers with the account it was signed in to, so signed
  out it drew as a bar with nothing under it. The section is removed from the
  cache at load (the one named `mysports`, or headed "Favorite Sports"), and a
  menu with none is returned as it came. Measured on the iPad on 2026-12-07:
  the cache went from three sections to two, and the WNBA pick still took row
  8 (`picked WNBA s:8`). The drawer was then captured open with `espntouch
  tap 37 39 2 1` and `scshot`, and the bar is not there: Home, Sports and the
  app's own rows only (`capture/screens/scorecenter-ipad-drawer-1.11.1-2026-12-07.png`).
  A tap *inside* the drawer cannot be injected: the app's own "More Sports"
  row does not respond to one either, so a row's own tap was not seen on the
  device.

## The rows are the app's own, 1.11.2

Reported on the iPad, 2026-12-07: the seven rows added by 1.11.1 neither opened
nor looked like the app's own. Both were one mistake: the row was *built* here
instead of taken from the app.

- **The row is a link and an identity, not a name.** The app's own rows carry
  `link.format` `dashboard` (the route a tap dispatches), a `linkId`, a `uid` and
  `context: sport`; the rows built in 1.11.1 carried `format: item` and none of
  the rest, so a tap dispatched nothing and the cell was not a sport's.
- **The sports were never missing.** The app keeps every one of them one tap
  deeper, in its own `More Sports` group: the WNBA (`sport=wnba`, `uid` 59), the
  college boards (`sport=ncf&groupId=80`, `sport=ncb&groupId=50`), MLS
  (`sport=soccer&groupId=770`), the Premier League (`sport=soccer&groupId=700`,
  named `English PL` there), LaLiga (`sport=soccer&groupId=740`) and Formula 1
  (`sport=auto&groupId=6`). The row is lifted out of that group as it stands and
  only renamed, so it looks and opens as the app's own rows do.
- **Nothing is invented.** A sport the app's own tree does not carry is left out,
  and the two meta rows 1.11.1 built (`format: item`) are dropped from the
  cache on the way, so a device that ran it converges on the same menu.
- **Measured on the iPad, 2026-12-07**: the cache went from 21 rows (14 and the
  seven 1.11.1 built) back to 14, each with the app's own link; selecting each
  row asked its own board (`dashboard?sport=mlb`, `…=nfl`, `…=nba`, `…=nhl`,
  `sport=golf&groupId=1` → `503`, `sport=auto&groupId=2`, `sport=ncf&groupId=80`,
  `sport=ncb&groupId=50`, `sport=wnba`, `sport=soccer&groupId=770`,
  `…=700`, `…=740`, `sport=auto&groupId=6`), and each board drew its own league
  (`NCAAF FBS (D1-A)`, `NCAAM Division I`, `WNBA`, `English PL`, `MLS`,
  `Spanish LALIGA`, `Formula 1`). `More Sports` opened its own submenu. Two cold
  restarts kept the 14 rows, and the app's four favourites, `defaultSport`,
  switches and interval survived the upgrade from 1.11.1.
- **The notifier was seen on the device in this build**: `start` read the store's
  `favourites 4, start 1, final 1, every 300 s`, four starts were `queued` for the
  favourite teams' next games, 41 were `withdrawn` when a game moved, and a test
  notice was `posted` and `shown`.
- **What was not seen on the device** is listed in `docs/VERIFICATION.md`: a
  finger's tap on a lifted row (the app's own selection call was used), the
  Settings page's own taps, a live final score, a queued start arriving after a
  force-quit, the notice bar's 6 s screenshot, and the iPhone's drawer rows.

## Every board's own category, 1.11.3

A board's STANDINGS panel was the app's dead route: `standings/build?sport=…`
answered `403` for a soccer or a college board, and for F1 it was answered with
NASCAR's standings, the board nearest the sport's name.

- **The app's group is ESPN's league id** (measured on the iPad on 2026-12-07:
  `soccer/leagues/eng.1` is 700, `esp.1` 740 and `usa.1` 770), so the category
  of every board is generated from ESPN's own league list: 333 leagues, 520
  boards, in `tweak/ESPNCategories.h`. A board ESPN no longer lists (a folded
  league, a country's lower division) keeps its sport's own league, so no board
  is left without a category and none is invented.
- **Headlines and Standings ask it** (`ESPNCategoryInURL`), and a game's own
  `ncb/gamecast?…` maps to its college board's box score.
- **Measured on the iPad on 2026-12-07**: the F1 board asked
  `sports/racing/f1/standings` (200, 3 884 B) and not NASCAR's, the Premier
  League's `sports/soccer/eng.1/standings` (200), LaLiga's
  `sports/soccer/esp.1/standings` (200), and the app's own six kept theirs.
  The college boards' STANDINGS tab was not pressed on the device: it is not a
  control the development channel can reach, so those two rest on the router
  tests (`ncf&groupId=80` → `football/college-football`).

## Every board has a STANDINGS control, 1.11.4

The iPad's board is its payload's sections side by side, and STANDINGS is a
`webview` section, not a tab: `{header: "Standings", type: "webview", url:
".../standings/build?<board>"}`. The app's own payload carries it for most
boards and leaves it out for others -- measured 2026-12-07, NCAAF has no
standings panel at all -- so `ESPNDashboardWithStandings` adds it where it is
missing, with the board's own `sport=` and `groupId=`, and the panel's url is
answered with that sport's own category.

Measured on the iPad on 2026-12-07 with 1.11.4: the NCAAF board's Standings
panel drew its own conference standings, East and West, with W/L/PCT/GB
(`capture/screens/scorecenter-ipad-ncaaf-standings-2026-12-07.png`), and the
NCAAM board's asked `basketball/mens-college-basketball/standings` (200,
39 987 B). The development channel reaches the panel with `panel NAME`, which
scrolls the strip the way a swipe does.

## The whole drawer, category by category, 1.11.5

Every board was resolved and each category asked for its news and its standings
on the device on 2026-12-07: 519 boards, 248 categories, 244 with live news and
161 with a standings table. The rest are cups, promotion play-offs and
individual sports that have no table on ESPN -- golf, MMA, lacrosse, tennis, the
charity shields -- where the tweak's own page says so.

Two misroutes were found and fixed in it: softball is
`baseball/college-softball`, not `softball/womens-college-softball` (which
answers 400), and boxing has no sport path on ESPN at all, so its board keeps
the app's own route and gets no Standings panel. Measured after the fix: the
boxing board asks nothing for standings, the softball board keeps its own
`Rankings` panel, and the NCAAF board's still answers
`football/college-football/standings` (200, 14 459 B).

## The iPhone, checked, 1.11.5

The phone was verified on 2026-12-07 with 1.11.5 over 1.11.4: its drawer is the
same 14 rows in the app's shape, the WNBA board's STANDINGS tab draws the
conference table, the NCAAF board's HEADLINES tab is
`football/college-football/news` (200, 7 960 B), its RANKINGS tab is the app's
own CFP page, the Videos tab is the live clip list, and a cold launch draws
THE LEAD with live games. The phone's board tabs are a `UITabBar`, so `tab N`
reaches them -- the iPad's are panels in a strip and need `panel NAME`.

## The launch pick and the dead buttons, 1.11.6

The drawer's table has two sections on this app (Home, then the sports), not
three, and the launch pick looked in section 2: it never found a row, so it tried
twenty times and opened the drawer on every try. It searches the last section now,
and hides the drawer outright (`hideMenu`) instead of toggling it. The log says
`picked NBA 14` once and the board asks `dashboard?sport=nba`. **The drawer is
still left as a ~90-pt strip on the iPad**, not fully closed: open.

The iPad has no `ESPNSCMacroButtonsView` in its binary, so a game's dead buttons
are stripped in the payload instead (`ESPNDashboardWithHeadlines`): only the
tweak's own `gamecast` link is kept. A picked date is passed through with its
`date=`, and answers 200 with that date's games.

## The phone opens on the chosen sport, 1.11.7

Settings' **Default sport** only reached the iPad: the launch pick lived in the
iPad dylib, and the phone's own `%ctor` did nothing with it. The phone has the
same drawer and the same menu table (2 sections, 1 and 14 rows), so the same pick
runs there now -- show the drawer, select the row through the table's own
delegate, hide it. Measured on the iPhone on 2026-12-07: default NBA ->
`picked NBA 2 14`, `dashboard?sport=nba` 200 with live games; default WNBA ->
`picked WNBA 8 14`, `dashboard?sport=wnba` 200. With no sport chosen nothing is
picked and the app's own Home stays.

## A date tapped was a day late, 1.11.8

ESPN's `date=YYYYMMDD` is a US day, and its games carry `gameDate` at 00:00Z of
the next UTC day; east of UTC (`timeOffset=480`), tapping DEC 18 asked
`date=20261218` and the games came back as 2026-12-19, so the strip lit DEC 19.
The asked day is moved back a day east of UTC now (`ESPNDateShiftedSuffix`),
leaving a refresh (`update`/`scope=current`, which already carries the shifted
date) alone. Measured on the iPhone on 2026-12-21: tapping DEC 18 dialled
`date=20261217` for the board and the events, and drew that day's games.

## The shift was taken twice, 1.11.9

The events request carries the date the board answered with (its
`subNav.current`), so shifting the board as well shifted the day twice: tapping
NOV 24 asked the events for NOV 23 and the tweak dialled NOV 22. Only `/v3/events`
is shifted now, and a day tapped is asked the events for that day and dialled a
day back once. The controlled tap on the device (iPhone, 2026-12-22) settled it: tapping the
label DEC 21 asked `date=20261222` for the board and the events, the tweak
dialled `20261221` (20 609 B, ten events with `gameDate 2026-12-22`), and the
strip lit DEC 21 with that day's games drawn.

## "Days follow": the device's own day, 1.11.10 (setting removed, 1.11.14)

Settings > RE-SPN had a picker, **Days follow** -- "ESPN's day (US)" (the
default) or "This device's day", kept in the store under `dayFollow`. The
device's day dialled the events date two days back east of UTC instead of one, so
a label's games were the ones played on that day where the phone is. Measured on
the iPhone on 2026-12-22: tapping the DEC 21 label with the device's day dialled
`date=20261220`, whose ten events are 04:00-11:00 on Dec 21 in PHT, and the
strip lit DEC 21.

It was removed: the strip lit a day behind whatever was asked, so no shift of
the request made the lit day the day tapped, and the setting changed nothing
you could see.

## The strip's light is the day tapped, 1.11.14

The wrong day was in the answers, not the request. The app lights the label a
day behind the board's `subNav.current`, and it asks the events for the board's
own day (its `subNav.current` day). So the tweak dials the board's date a day
back (`ESPNDateBackURL`: ESPN's `date` is a US day, so a day's games are the
ones it answers for the day before) and moves the board's `subNav.current` two
days on (`ESPNDashboardWithLocalDay`), so the app lights the label tapped. A
board with no date asked -- the app's default, ESPN's US today -- is moved the
same two days, so it lights today. The events are left as dialled: they are
asked for the board's day, which is that day's games already.

Measured on the iPhone on 2026-12-22 (PHT): tapping DEC 23 asked the board
`date=20261223`, dialled `20261222`; the app then asked the events
`date=20261222`, which is left alone; the strip lit DEC 23 and drew 12/23 -
8:00 AM TOR - WSH, 9:00 AM DET - OKC, 11:30 AM DAL - GS. Tapping DEC 22 drew
today's games (SAC - ORL, PHI - CHA, NY - CLE ...), the same as the board the
app opens on, and the strip lit DEC 22 on launch. Tapping DEC 20 lit DEC 20 and
drew that day's finals (POR 119 - CHA 108, ORL 91 - ATL 99 ...).

## The iPad's strip, and no notice bar, 1.11.15

ScoreCenterXL asks its board with no `date=` until a day is tapped, and that
one payload holds the games as well: its `subNav.current` reads 17:00Z, 01:00
the next morning in PHT, and the app lights that local day. So a date tapped
was answered for its US day and the strip lit the day after it -- measured on
the iPad on 2026-12-23: tapping DEC 24 asked `date=20261224`, whose
`subNav.current` read 2026-12-24T17:00:00Z, and the strip lit DEC 25. The
iPad protocol dials the board's date a day back now (`ESPNDateBackURL`), as the
phone's does, and the strip lights the label tapped with its games drawn
(12/24 - 8:00 AM CAVALIERS - WIZARDS ...). An `update` refresh carries the
board's own date and is left alone.

The notice bar is removed from both dylibs and Settings (`ESPNBanner.h` is
gone): notices are the device's own, shown by iOS while the app is not on
screen and kept in Notification Center. A notice that fires while ScoreCenter
is on screen is handed to its delegate and left there. "Send a test notice"
queues its notice ten seconds out from the Settings app, so leaving Settings
shows it.

## Next steps

1. Logo timeouts, 0.8.2. An image that fails is retried once on the other CDN
   name, images get a 12 s leash instead of 25 s, and the host that stopped
   answering gets 6 s. A run on the device sits at 0 timeouts. The retry path
   itself was never seen: forcing a failure by pointing `a.espncdn.com` at
   `127.0.0.1` in `/etc/hosts` did not reach the app, which kept answering
   `200`, so the retry is covered by the router tests and the mirror is checked
   live, but it has not fired end to end.
2. Synthesizer for `v3/events`. Only if ESPN drops `www.espn.com/allsports`
   altogether. Until then the host swap is enough.
3. A Settings-side write, once a tap injector works on the iPad or the phone.
   The page's own write was measured on the iPad in 1.11.0, so what is left is
   driving it by a finger: no tap injector reaches the Settings app on either
   device, and `prefs:root=` does not navigate on iOS 6.
4. A live final score and a queued start arriving after a force-quit, when a
   favourite's game is under way in a session of its own: both paths are the
   notifier's own and are in `tests/notify_test.m`, but the boards in this
   session were all final already.
5. The iPhone's drawer rows, once its drawer table can be reached while closed:
   the seven rows are the same dictionaries the iPad selects.

