// What RE-SPN saves on the device: favourite teams, the two alert switches,
// how often ESPN is asked, and the board the iPad opens on. One store, three
// readers: the iPhone dylib, the iPad dylib and the Settings bundle. No two of
// those share an object, so the store is a plist file in ScoreCenter's own
// container, which the unsandboxed Settings app can read and write too.
//
// Foundation only, so `tests/favorites_test.m` can build this file on its own.

#import <Foundation/Foundation.h>

// The .xm files are Objective-C++, so everything here is given C linkage:
// without this the two dylibs link against mangled names that do not exist.
#ifdef __cplusplus
extern "C" {
#endif

// The domain the store's plist is named after. Not a bundle identifier: the
// Settings bundle's own domain is its bundle's (RESPNPrefs), and an app process
// has none of its own, so the store names one both can reach.
extern NSString *const kESPNStoreDomain;

// The leagues RE-SPN handles, most likely in season first -- the order the Home
// walk tries them in. Each is a dictionary:
//
//   slug    what the app calls the sport (nba, eng.1, auto)
//   title   what Settings shows (NBA, Premier League, NASCAR)
//   drawer  the iPad drawer's own row for it, empty when it has none
//   teams   whether ESPN lists teams for the sport; NASCAR and F1 are ranked by
//           driver, and their team routes answer 302 with no body at all
extern NSArray *ESPNLeagues(void);
extern NSString *ESPNLeagueTitle(NSString *slug);
extern NSString *ESPNLeagueDrawerTitle(NSString *slug);
extern NSString *ESPNLeagueForDrawerTitle(NSString *title);
extern NSString *ESPNLeagueSportPath(NSString *slug);
extern BOOL ESPNLeaguePicksTeams(NSString *slug);

// The name the drawer carries a row for, and the rows every league gets: the
// app's own six are MLB, NFL, NBA, NHL, PGA and NASCAR, and the rest are
// lifted into the drawer from the app's own "More Sports" group (see
// ESPNDrawerWithSports). Each row is {title, hoist}: the name the section
// shows, and the name the app's own row carries inside that group.
extern NSString *ESPNLeagueMenuTitle(NSString *slug);
extern NSArray *ESPNMenuLeagueRows(void);

// Favourites, saved on this device: no account, no ESPN sign-in. Keyed
// "slug:teamId", so a team is added and removed by the pair the scoreboard
// already carries and no name ever has to match.
extern NSDictionary *ESPNFavourites(void);
extern BOOL ESPNFavouriteContains(NSString *slug, NSString *teamId);
extern NSArray *ESPNFavouriteTeams(NSString *slug);   // id, abbreviation, name
extern NSArray *ESPNFavouriteLeagues(void);           // slugs that have one
extern NSInteger ESPNFavouriteCount(void);
extern void ESPNFavouriteToggle(NSString *slug, NSString *teamId,
                                NSString *abbreviation, NSString *name);

// Alerts: the two switches, and how often the tweak asks ESPN.
extern BOOL ESPNStartAlertsEnabled(void);
extern BOOL ESPNFinalAlertsEnabled(void);
extern BOOL ESPNAnyAlertsEnabled(void);
extern void ESPNSetStartAlertsEnabled(BOOL on);
extern void ESPNSetFinalAlertsEnabled(BOOL on);
extern double ESPNCheckInterval(void);
extern void ESPNSetCheckInterval(double seconds);
extern NSArray *ESPNCheckIntervalChoices(void);        // seconds, as numbers

// The board the iPad opens on, and the sport picked in its drawer.
extern NSString *ESPNDefaultSport(void);
extern void ESPNSetDefaultSport(NSString *slug);

// Which day the date strip follows: `espn`, ESPN's own day (a US day), or
// `device`, the day where the phone is. East of UTC ESPN's games fall on the
// day after a label, so a day tapped is asked a day late; the device's day asks
// a day further back, so a label's games are those played on that day.
extern NSString *ESPNDayFollow(void);
extern void ESPNSetDayFollow(NSString *value);
extern NSArray *ESPNDayFollowChoices(void);         // {value, title}

// A game is announced once. What has been sent is kept by kind and event, so a
// second check of the same board never posts the same final score twice.
extern NSDictionary *ESPNSeenNotices(void);
extern BOOL ESPNNoticeWasSeen(NSString *kind, NSString *eventId);
extern void ESPNMarkNoticeSeen(NSString *kind, NSString *eventId);
extern void ESPNPruneSeenNotices(void);
extern void ESPNPruneSeenNoticesAt(double now);        // the Mac tests pass a time

// The game starts already handed to the device's notification queue. Keyed by
// event, holding the ISO date they were queued for, so a game that moved is
// queued again at its new time instead of twice at the old one.
extern NSDictionary *ESPNScheduledStarts(void);
extern void ESPNScheduleStart(NSString *eventId, NSString *isoDate);
extern void ESPNUnscheduleStart(NSString *eventId);

// The team list last read for a league, so Settings opens with names in hand:
// a dictionary of `at` (when it was read) and `teams`.
extern NSDictionary *ESPNCachedTeams(NSString *slug);
extern void ESPNCacheTeams(NSString *slug, NSArray *teams);

// A test notice the Settings page asks for: ScoreCenter posts it at its next
// check, where its own bar is drawn, and the next check clears it.
extern BOOL ESPNTestNoticeDue(void);
extern void ESPNSetTestNoticeDue(BOOL due);

// The Mac tests point the store at a file of their own; nothing else calls it.
extern void ESPNStoreUseFile(NSString *path);

// "final:401937096", the key a notice is remembered and checked by.
extern NSString *ESPNNoticeKey(NSString *kind, NSString *eventId);

#ifdef __cplusplus
}
#endif
