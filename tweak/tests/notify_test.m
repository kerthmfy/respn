// Checks what the alerts read out of ESPN's feeds, and when they post one.
// Build and run on the Mac:
//
//   clang -fobjc-arc -framework Foundation tweak/tests/notify_test.m \
//         tweak/ESPNStore.m tweak/ESPNNotify.m -o /tmp/nt && /tmp/nt
//
// It is not compiled into the tweak (Theos only globs the tweak directory
// itself, and this lives in tests/). The payloads are the shapes the feeds
// answered on 2026-12-07, trimmed to what the reader looks at.

#import <Foundation/Foundation.h>
#import "../ESPNStore.h"
#import "../ESPNNotify.h"

static int failures = 0;

static void expect(NSString *what, BOOL yes) {
    if (yes) {
        printf("ok   %s\n", [what UTF8String]);
        return;
    }
    printf("FAIL %s\n", [what UTF8String]);
    failures++;
}

static void expectText(NSString *what, NSString *got, NSString *want) {
    if (got == want || [got isEqualToString:want]) {
        printf("ok   %s\n     -> %s\n", [what UTF8String], got ? [got UTF8String] : "(nil)");
        return;
    }
    printf("FAIL %s\n     want %s\n     got  %s\n", [what UTF8String],
           want ? [want UTF8String] : "(nil)", got ? [got UTF8String] : "(nil)");
    failures++;
}

static void expectCount(NSString *what, NSInteger got, NSInteger want) {
    if (got == want) {
        printf("ok   %s\n     -> %ld\n", [what UTF8String], (long)got);
        return;
    }
    printf("FAIL %s\n     want %ld\n     got  %ld\n", [what UTF8String],
           (long)want, (long)got);
    failures++;
}

static NSData *json(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSSet *ids(NSArray *values) {
    return [NSSet setWithArray:values];
}

static void expectDate(NSString *what, NSString *iso,
                       NSInteger year, NSInteger month, NSInteger day,
                       NSInteger hour, NSInteger minute) {
    NSDate *date = ESPNDateFromISO(iso);
    if (!date) {
        printf("FAIL %s (not read at all)\n", [what UTF8String]);
        failures++;
        return;
    }
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    [calendar setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
    NSDateComponents *parts = [calendar components:(NSCalendarUnitYear | NSCalendarUnitMonth |
                                                  NSCalendarUnitDay | NSCalendarUnitHour |
                                                  NSCalendarUnitMinute)
                                          fromDate:date];
    if ([parts year] == year && [parts month] == month && [parts day] == day &&
        [parts hour] == hour && [parts minute] == minute) {
        printf("ok   %s\n     -> %04ld-%02ld-%02ldT%02ld:%02ldZ\n", [what UTF8String],
               (long)year, (long)month, (long)day, (long)hour, (long)minute);
        return;
    }
    printf("FAIL %s\n     want %04ld-%02ld-%02ldT%02ld:%02ldZ\n     got  %04ld-%02ld-%02ldT%02ld:%02ldZ\n",
           [what UTF8String], (long)year, (long)month, (long)day, (long)hour, (long)minute,
           (long)[parts year], (long)[parts month], (long)[parts day],
           (long)[parts hour], (long)[parts minute]);
    failures++;
}

static const char *kTeams =
    "{\"sports\":[{\"leagues\":[{\"teams\":["
    "{\"team\":{\"id\":\"10\",\"abbreviation\":\"HOU\",\"displayName\":\"Houston Rockets\"}},"
    "{\"team\":{\"id\":\"21\",\"abbreviation\":\"PHX\",\"displayName\":\"Phoenix Suns\"}},"
    "{\"team\":{\"id\":\"7\",\"abbreviation\":\"DEN\",\"displayName\":\"Denver Nuggets\"}}"
    "]}]}]}";

static const char *kTeam =
    "{\"team\":{\"id\":\"10\",\"nextEvent\":[{\"id\":\"401937117\","
    "\"date\":\"2026-12-11T03:30Z\",\"shortName\":\"HOU @ LAC\"}]}}";

// One board, three games: a favourite's final, a favourite's game in progress,
// and a game between two teams that are not followed.
static const char *kBoard =
    "{\"events\":["
    "{\"id\":\"401937096\",\"date\":\"2026-12-06T20:30Z\","
    "\"status\":{\"type\":{\"state\":\"post\"}},"
    "\"competitions\":[{\"competitors\":["
    "{\"homeAway\":\"home\",\"score\":\"121\",\"team\":{\"id\":\"10\",\"abbreviation\":\"HOU\"}},"
    "{\"homeAway\":\"away\",\"score\":\"110\",\"team\":{\"id\":\"21\",\"abbreviation\":\"PHX\"}}"
    "]}]},"
    "{\"id\":\"401937102\",\"date\":\"2026-12-07T03:00Z\","
    "\"status\":{\"type\":{\"state\":\"in\"}},"
    "\"competitions\":[{\"competitors\":["
    "{\"homeAway\":\"home\",\"score\":\"61\",\"team\":{\"id\":\"7\",\"abbreviation\":\"DEN\"}},"
    "{\"homeAway\":\"away\",\"score\":\"59\",\"team\":{\"id\":\"23\",\"abbreviation\":\"SAC\"}}"
    "]}]},"
    "{\"id\":\"401937200\",\"date\":\"2026-12-08T00:00Z\","
    "\"status\":{\"type\":{\"state\":\"pre\"}},"
    "\"competitions\":[{\"competitors\":["
    "{\"homeAway\":\"home\",\"team\":{\"id\":\"11\",\"abbreviation\":\"IND\"}},"
    "{\"homeAway\":\"away\",\"team\":{\"id\":\"14\",\"abbreviation\":\"MIA\"}}"
    "]}]}]}";

int main(void) {
    @autoreleasepool {
        NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"respn-store-test-%d.plist", (int)getpid()]];
        [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
        ESPNStoreUseFile(file);

        // The routes: plain http, the site API's own paths, and the limit that
        // stops the college list at 50 of its teams.
        expectText(@"the NBA's team list", [ESPNTeamsAPIURL(@"nba") absoluteString],
                   @"http://site.web.api.espn.com/apis/site/v2/sports/basketball/nba"
                    "/teams?limit=1000");
        expectText(@"one team", [ESPNTeamAPIURL(@"nba", @"10") absoluteString],
                   @"http://site.web.api.espn.com/apis/site/v2/sports/basketball/nba/teams/10");
        expectText(@"the board", [ESPNScoreboardAPIURL(@"ncaam") absoluteString],
                   @"http://site.web.api.espn.com/apis/site/v2/sports/basketball"
                    "/mens-college-basketball/scoreboard");
        expectText(@"a league with no sport path", [ESPNTeamsAPIURL(@"xfl") absoluteString], nil);
        expectText(@"a team with no id", [ESPNTeamAPIURL(@"nba", nil) absoluteString], nil);

        // The dates, read as UTC whatever the Mac's own zone is.
        expectDate(@"a date with no seconds", @"2026-12-11T03:30Z", 2026, 12, 11, 3, 30);
        expectDate(@"a date with seconds", @"2026-12-06T20:30:00Z", 2026, 12, 6, 20, 30);
        expect(@"three letters are not a date", ESPNDateFromISO(@"nope") == nil);
        expect(@"an empty string is not a date", ESPNDateFromISO(@"") == nil);

        // A league's teams: read by name, whatever the order they came in.
        NSArray *teams = ESPNTeamsInPayload(json(kTeams));
        expectCount(@"three teams", (NSInteger)[teams count], 3);
        expectText(@"Denver first", [[teams objectAtIndex:0] objectForKey:@"name"],
                   @"Denver Nuggets");
        expectText(@"its id", [[teams objectAtIndex:0] objectForKey:@"id"], @"7");
        expectText(@"then Houston", [[teams objectAtIndex:1] objectForKey:@"abbreviation"], @"HOU");
        expectCount(@"no payload, no teams", (NSInteger)[ESPNTeamsInPayload(nil) count], 0);

        // A team's next game, and what it is called.
        NSDictionary *next = ESPNNextGameInTeamPayload(json(kTeam), @"nba");
        expectText(@"the next game's id", [next objectForKey:@"event"], @"401937117");
        expectText(@"its text", [next objectForKey:@"text"], @"HOU @ LAC");
        expectText(@"its start", [next objectForKey:@"start"], @"2026-12-11T03:30Z");
        expect(@"a team with no next game", ESPNNextGameInTeamPayload(json("{\"team\":{}}"),
                                                                     @"nba") == nil);

        // The board: only the followed teams' games, a final by its score and a
        // game under way by its teams.
        NSArray *games = ESPNFavouriteGamesInScoreboard(json(kBoard), @"nba",
                                                        ids([NSArray arrayWithObjects:
                                                             @"10", @"23", nil]));
        expectCount(@"two games are followed", (NSInteger)[games count], 2);
        expectText(@"the final's text", [[games objectAtIndex:0] objectForKey:@"text"],
                   @"Final: PHX 110, HOU 121");
        expectText(@"the final's state", [[games objectAtIndex:0] objectForKey:@"state"],
                   @"post");
        expectText(@"the live game's text", [[games objectAtIndex:1] objectForKey:@"text"],
                   @"SAC @ DEN");
        expectText(@"the live game's state", [[games objectAtIndex:1] objectForKey:@"state"],
                   @"in");

        // The finals to announce: one, once.
        NSDictionary *seen = [NSDictionary dictionary];
        NSArray *finals = ESPNPlanFinals(games, seen);
        expectCount(@"one final to announce", (NSInteger)[finals count], 1);
        expectText(@"it is the final", [[finals objectAtIndex:0] objectForKey:@"kind"],
                   @"final");
        expectText(@"with its text", [[finals objectAtIndex:0] objectForKey:@"text"],
                   @"Final: PHX 110, HOU 121");
        expectText(@"keyed by its event",
                   [[finals objectAtIndex:0] objectForKey:@"event"], @"401937096");

        NSDictionary *already = [NSDictionary dictionaryWithObject:[NSDate date]
                                                           forKey:@"final:401937096"];
        expectCount(@"a final already announced is not announced again",
                    (NSInteger)[ESPNPlanFinals(games, already) count], 0);

        // The game starts: queued ahead of time, withdrawn when the game moves
        // or is no longer the team's next one, and never queued twice.
        double now = [ESPNDateFromISO(@"2026-12-07T00:00Z") timeIntervalSinceReferenceDate];
        NSArray *nextGames = [NSArray arrayWithObject:
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"401937117", @"event", @"HOU @ LAC", @"text",
             @"2026-12-11T03:30Z", @"start", nil]];

        NSDictionary *plan = ESPNPlanSchedules(nextGames, [NSDictionary dictionary], now);
        expectCount(@"one start is queued", (NSInteger)[[plan objectForKey:@"schedule"] count], 1);
        expectCount(@"nothing is withdrawn", (NSInteger)[[plan objectForKey:@"cancel"] count], 0);
        NSDictionary *queued = [[plan objectForKey:@"schedule"] objectAtIndex:0];
        NSDate *fire = [queued objectForKey:@"fire"];
        expect(@"it is queued for the game's own time",
               fire && fabs([fire timeIntervalSinceDate:
                    ESPNDateFromISO(@"2026-12-11T03:30Z")]) < 1.0);

        NSDictionary *same = [NSDictionary dictionaryWithObject:@"2026-12-11T03:30Z"
                                                        forKey:@"401937117"];
        plan = ESPNPlanSchedules(nextGames, same, now);
        expectCount(@"a start already queued is left alone",
                    (NSInteger)[[plan objectForKey:@"schedule"] count], 0);
        expectCount(@"and nothing is withdrawn",
                    (NSInteger)[[plan objectForKey:@"cancel"] count], 0);

        NSDictionary *moved = [NSDictionary dictionaryWithObject:@"2026-12-12T03:30Z"
                                                         forKey:@"401937117"];
        plan = ESPNPlanSchedules(nextGames, moved, now);
        expectCount(@"a game that moved is queued again",
                    (NSInteger)[[plan objectForKey:@"schedule"] count], 1);
        expectCount(@"and its old start is withdrawn",
                    (NSInteger)[[plan objectForKey:@"cancel"] count], 1);
        expectText(@"by its event", [[plan objectForKey:@"cancel"] objectAtIndex:0],
                   @"401937117");

        NSDictionary *gone = [NSDictionary dictionaryWithObject:@"2026-12-20T03:30Z"
                                                        forKey:@"401937999"];
        plan = ESPNPlanSchedules(nextGames, gone, now);
        expectCount(@"a game that is no longer next is withdrawn",
                    (NSInteger)[[plan objectForKey:@"cancel"] count], 1);
        expectCount(@"and this team's next game is queued",
                    (NSInteger)[[plan objectForKey:@"schedule"] count], 1);

        NSArray *started = [NSArray arrayWithObject:
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"401937117", @"event", @"HOU @ LAC", @"text",
             @"2026-12-06T03:30Z", @"start", nil]];
        plan = ESPNPlanSchedules(started, [NSDictionary dictionary], now);
        expectCount(@"a game under way is not queued",
                    (NSInteger)[[plan objectForKey:@"schedule"] count], 0);

        printf("\n%s (%d failure%s)\n", failures ? "FAILED" : "all good",
               failures, failures == 1 ? "" : "s");
        return failures ? 1 : 0;
    }
}
