// What the alerts read out of ESPN's own feeds, and when to post one. Every
// function here is a pure function of the bytes it is handed, so
// `tests/notify_test.m` can pin the shapes on the Mac.
//
// The three routes, measured 2026-12-07 and all over plain http like the rest of
// this project (the device's https answers 000 to the same URLs):
//
//   .../sports/basketball/nba/teams?limit=1000      30 teams, 134 851 B
//   .../sports/basketball/nba/teams/10               one team and nextEvent
//   .../sports/basketball/nba/scoreboard             today's board, 158 677 B
//
// The team list is paged: without `limit`, the college list stops at 50 of its
// 365 (NCAAM) and 763 (NCAAF) teams, so the limit is always sent. The news
// route is not here: the scoreboard and the teams are, and both answer a desktop
// user agent where the app's own is refused.

#import <Foundation/Foundation.h>
#import "ESPNStore.h"

// The .xm files are Objective-C++, so everything here is given C linkage:
// without this the two dylibs link against mangled names that do not exist.
#ifdef __cplusplus
extern "C" {
#endif

extern NSURL *ESPNTeamsAPIURL(NSString *slug);            // ?limit=1000
extern NSURL *ESPNTeamAPIURL(NSString *slug, NSString *teamId);
extern NSURL *ESPNScoreboardAPIURL(NSString *slug);       // today's board

// The user agent these routes accept: the desktop one, because the app's own is
// refused (measured 2026-12-06: the news took 19 s for ScoreCenter/82 where a
// desktop one took 0.086 s). The same one the iPad's news fetch sends.
extern NSString *const kESPNFeedUserAgent;

// A league's team list: each {id, abbreviation, name}, by name.
extern NSArray *ESPNTeamsInPayload(NSData *json);

// A team's own next game: {event, league, start (ISO), text ("HOU @ LAC")},
// or nil when it has none, or when its date cannot be read (nothing to queue).
extern NSDictionary *ESPNNextGameInTeamPayload(NSData *json, NSString *slug);

// The games of a league's board that a favourite plays in: each {event, league,
// state ("pre", "in" or "post"), start (ISO), text}. The text is the final
// score once the game is over and "AWAY @ HOME" before it.
extern NSArray *ESPNFavouriteGamesInScoreboard(NSData *json, NSString *slug,
                                               NSSet *teamIds);

// The finals to announce now: each {kind, event, text}.
extern NSArray *ESPNPlanFinals(NSArray *games, NSDictionary *seen);

// The game starts to queue, and the ones whose date moved or whose game is gone:
// `schedule` is each {event, text, fire (NSDate), start (ISO)}, `cancel` is the
// event ids whose queued notice no longer stands.
extern NSDictionary *ESPNPlanSchedules(NSArray *nextGames,
                                       NSDictionary *scheduled, double now);

// "2026-12-11T03:30Z" as an instant; nil when it cannot be read. The format
// is fixed, so it is read as UTC rather than in the device's own zone.
extern NSDate *ESPNDateFromISO(NSString *text);

#ifdef __cplusplus
}
#endif
