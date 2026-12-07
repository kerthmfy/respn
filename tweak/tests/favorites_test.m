// Checks the shared store: the leagues RE-SPN names, favourites, the two alert
// switches, the check interval, the iPad's board, and what has been announced.
// Build and run on the Mac:
//
//   clang -fobjc-arc -framework Foundation tweak/tests/favorites_test.m \
//         tweak/ESPNStore.m -o /tmp/ft && /tmp/ft
//
// It is not compiled into the tweak (Theos only globs the tweak directory
// itself, and this lives in tests/). Every check runs in a domain of its own, so
// the Mac's own preferences are never read or written.

#import <Foundation/Foundation.h>
#import "../ESPNStore.h"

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
        printf("ok   %s\n     -> %s\n", [what UTF8String],
               (got ?: @"(nil)") ? [got UTF8String] : "(nil)");
        return;
    }
    printf("FAIL %s\n     want %s\n     got  %s\n", [what UTF8String],
           (want ? [want UTF8String] : "(nil)"),
           (got ? [got UTF8String] : "(nil)"));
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

int main(void) {
    @autoreleasepool {
        // A file of this run's own: nothing is read from or written to a real
        // one, and nothing is left behind.
        NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"respn-store-test-%d.plist", (int)getpid()]];
        [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
        ESPNStoreUseFile(file);

        // The leagues: named once, and mapped both ways to the drawer's rows.
        expectCount(@"twelve leagues are named", (NSInteger)[ESPNLeagues() count], 12);
        expectText(@"nba's title", ESPNLeagueTitle(@"nba"), @"NBA");
        expectText(@"eng.1's title", ESPNLeagueTitle(@"eng.1"), @"Premier League");
        expectText(@"auto's drawer row", ESPNLeagueDrawerTitle(@"auto"), @"NASCAR");
        expectText(@"the NBA is the drawer's own row", ESPNLeagueDrawerTitle(@"nba"), @"NBA");
        expectText(@"the drawer's NBA row is nba",
                   ESPNLeagueForDrawerTitle(@"NBA"), @"nba");
        expectText(@"the drawer's NASCAR row is auto",
                   ESPNLeagueForDrawerTitle(@"nascar"), @"auto");
        expectText(@"a college league has no drawer row",
                   ESPNLeagueDrawerTitle(@"ncaam"), nil);
        expectText(@"nba's sport path", ESPNLeagueSportPath(@"nba"), @"basketball/nba");
        expectText(@"auto's sport path", ESPNLeagueSportPath(@"auto"),
                   @"racing/nascar-premier");
        expectText(@"ncaaf's sport path", ESPNLeagueSportPath(@"ncaaf"),
                   @"football/college-football");
        expect(@"nba lists teams", ESPNLeaguePicksTeams(@"nba"));
        expect(@"NASCAR lists no teams", !ESPNLeaguePicksTeams(@"auto"));
        expect(@"Formula 1 lists no teams", !ESPNLeaguePicksTeams(@"f1"));
        expectText(@"an unknown league has no title", ESPNLeagueTitle(@"xfl"), nil);

        // Every league gets a drawer row: the app's own six carry its name, and
        // the rest carry the league's own (measured 2026-12-07: the drawer lists
        // MLB, NFL, NBA, NHL, PGA and NASCAR, and the WNBA has a board too).
        expectText(@"the WNBA's row is named after the league",
                   ESPNLeagueMenuTitle(@"wnba"), @"WNBA");
        expectText(@"the app's NASCAR row keeps its own name",
                   ESPNLeagueMenuTitle(@"auto"), @"NASCAR");
        expectCount(@"every league has a drawer row",
                    (NSInteger)[ESPNMenuLeagueRows() count],
                    (NSInteger)[ESPNLeagues() count]);

        // Favourites: added and removed by the pair, and sorted by name.
        expectCount(@"nothing is followed yet", ESPNFavouriteCount(), 0);
        ESPNFavouriteToggle(@"nba", @"10", @"HOU", @"Houston Rockets");
        ESPNFavouriteToggle(@"nba", @"21", @"PHX", @"Phoenix Suns");
        expectCount(@"two teams are followed", ESPNFavouriteCount(), 2);
        expect(@"HOU is followed", ESPNFavouriteContains(@"nba", @"10"));
        expect(@"BOS is not followed", !ESPNFavouriteContains(@"nba", @"2"));
        NSArray *teams = ESPNFavouriteTeams(@"nba");
        expectCount(@"both are in the NBA", (NSInteger)[teams count], 2);
        expectText(@"sorted by name: Houston first",
                   [[teams objectAtIndex:0] objectForKey:@"abbreviation"], @"HOU");
        expectText(@"then Phoenix", [[teams objectAtIndex:1] objectForKey:@"abbreviation"], @"PHX");
        expectCount(@"and in no other league", (NSInteger)[ESPNFavouriteTeams(@"mlb") count], 0);
        expectText(@"the NBA is the league with one",
                   [ESPNFavouriteLeagues() objectAtIndex:0], @"nba");
        ESPNFavouriteToggle(@"nba", @"10", @"HOU", @"Houston Rockets");
        expectCount(@"one left after the same tap", ESPNFavouriteCount(), 1);
        expect(@"HOU is no longer followed", !ESPNFavouriteContains(@"nba", @"10"));

        // The switches, the interval and the board: their defaults, and what a
        // page writes being what both dylibs read.
        expect(@"game starts are on by default", ESPNStartAlertsEnabled());
        expect(@"final scores are on by default", ESPNFinalAlertsEnabled());
        expect(@"any alert is on", ESPNAnyAlertsEnabled());
        ESPNSetStartAlertsEnabled(NO);
        ESPNSetFinalAlertsEnabled(NO);
        expect(@"game starts are off", !ESPNStartAlertsEnabled());
        expect(@"no alert is on", !ESPNAnyAlertsEnabled());
        ESPNSetStartAlertsEnabled(YES);

        expect(@"a minute is the default check", ESPNCheckInterval() == 60.0);
        ESPNSetCheckInterval(30.0);
        expect(@"half a minute is kept", ESPNCheckInterval() == 30.0);
        ESPNSetCheckInterval(5.0);
        expect(@"five seconds is refused", ESPNCheckInterval() == 30.0);
        expectCount(@"four intervals are offered",
                    (NSInteger)[ESPNCheckIntervalChoices() count], 4);

        expectText(@"the iPad opens on the NBA", ESPNDefaultSport(), @"nba");
        ESPNSetDefaultSport(@"mlb");
        expectText(@"and on the MLB once picked", ESPNDefaultSport(), @"mlb");
        ESPNSetDefaultSport(@"xfl");
        expectText(@"an unknown sport is refused", ESPNDefaultSport(), @"mlb");
        ESPNSetDefaultSport(@"wnba");
        expectText(@"the WNBA is a board Settings can pick",
                   ESPNDefaultSport(), @"wnba");
        ESPNSetDefaultSport(@"mlb");

        // A final is announced once, and forgotten after a week.
        expect(@"nothing has been announced", !ESPNNoticeWasSeen(@"final", @"401937096"));
        ESPNMarkNoticeSeen(@"final", @"401937096");
        expect(@"the final has been announced", ESPNNoticeWasSeen(@"final", @"401937096"));
        expect(@"its game start has not",
               !ESPNNoticeWasSeen(@"start", @"401937096"));
        double now = [NSDate timeIntervalSinceReferenceDate];
        ESPNPruneSeenNoticesAt(now + 6.0 * 24.0 * 3600.0);
        expect(@"six days later it is still remembered",
               ESPNNoticeWasSeen(@"final", @"401937096"));
        ESPNPruneSeenNoticesAt(now + 8.0 * 24.0 * 3600.0);
        expect(@"eight days later it is forgotten",
               !ESPNNoticeWasSeen(@"final", @"401937096"));

        // A queued game start is remembered by event, and forgotten when it is
        // withdrawn.
        expect(@"nothing is queued", [[ESPNScheduledStarts() allKeys] count] == 0);
        ESPNScheduleStart(@"401937117", @"2026-12-11T03:30Z");
        expectText(@"the queued start is kept",
                   [ESPNScheduledStarts() objectForKey:@"401937117"],
                   @"2026-12-11T03:30Z");
        ESPNUnscheduleStart(@"401937117");
        expect(@"withdrawn, it is gone", [[ESPNScheduledStarts() allKeys] count] == 0);

        // The team list Settings opens with.
        expect(@"no team list is saved yet", ESPNCachedTeams(@"nba") == nil);
        ESPNCacheTeams(@"nba", [NSArray arrayWithObject:
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"10", @"id", @"HOU", @"abbreviation", @"Houston Rockets", @"name", nil]]);
        expectCount(@"the saved list is read back",
                    (NSInteger)[[ESPNCachedTeams(@"nba") objectForKey:@"teams"] count], 1);
        expect(@"and only for its league", ESPNCachedTeams(@"mlb") == nil);

        printf("\n%s (%d failure%s)\n", failures ? "FAILED" : "all good",
               failures, failures == 1 ? "" : "s");
        return failures ? 1 : 0;
    }
}
