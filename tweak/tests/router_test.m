// Checks the host swap against the URLs ScoreCenter 3.2 actually asks for.
// Build and run on the Mac:
//
//   clang -fobjc-arc -framework Foundation tweak/tests/router_test.m -o /tmp/rt && /tmp/rt
//
// It is not compiled into the tweak (Theos only globs the tweak directory
// itself, and this lives in tests/).

#import <Foundation/Foundation.h>
#import "../ESPNRouter.h"

static int failures = 0;

static void expect(NSString *what, NSString *got, NSString *want) {
    if (got && [got isEqualToString:want]) {
        printf("ok   %s\n     -> %s\n", [what UTF8String], [got UTF8String]);
    } else {
        const char *g = got ? [got UTF8String] : "(nil)";
        printf("FAIL %s\n     want %s\n     got  %s\n", [what UTF8String],
               [want UTF8String], g);
        failures++;
    }
}

// An image is answered over http, where the CDNs still answer (measured
// 2026-12-07: https on a.espncdn.com answers 000 on this device), so a logo's
// candidate is the same image with the plain scheme.
static void expectPlainHTTP(NSString *what, NSString *asked, NSString *want) {
    NSArray *c = ESPNCandidatesForURL([NSURL URLWithString:asked]);
    if ([c count] != 1) {
        printf("FAIL %s (%lu candidates)\n", [what UTF8String],
               (unsigned long)[c count]);
        failures++;
        return;
    }
    expect(what, [[c objectAtIndex:0] absoluteString], want);
}

static void expectPassThrough(NSString *what, NSURL *url) {
    NSArray *c = ESPNCandidatesForURL(url);
    if ([c count] == 0) printf("ok   %s (passed through)\n", [what UTF8String]);
    else { printf("FAIL %s (rewritten to %s)\n", [what UTF8String],
                  [[[c objectAtIndex:0] absoluteString] UTF8String]); failures++; }
}

int main(void) {
    @autoreleasepool {
        // The bootstrap that tells the app where everything is.
        expect(@"startup",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.go.com/allsports/scorecenter/startup"]) objectAtIndex:0]
                absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/startup");

        expect(@"main (urlFormats table)",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/main"]) objectAtIndex:0]
                absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/main");

        // The scoreboard itself, per sport, from the menu's dashboard link.
        expect(@"dashboard sport=nfl",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/dashboard?sport=nfl"])
                objectAtIndex:0] absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/dashboard?sport=nfl");

        expect(@"dashboard sport=mlb&date",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/dashboard?sport=mlb&date=20260906"])
                objectAtIndex:0] absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/dashboard?sport=mlb&date=20260906");

        // A game tile.
        expect(@"event build",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/event/build?eventId=401873096"])
                objectAtIndex:0] absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/event/build?eventId=401873096");

        // Home / My Teams: the myESPN panel is empty for a signed-out app, so
        // the default sport's board is dialled there instead, and the dashboard
        // builder the template includes is still the second try.
        NSURL *home = [NSURL URLWithString:
            @"http://scores.espn.go.com/esi/scorecenter/feed.esi?sport=top&teams=6,17&games="];
        expect(@"feed.esi is the Home row", ESPNIsHomeFeedURL(home) ? @"yes" : @"no", @"yes");
        NSArray *feed = ESPNCandidatesForURLPreferring(home, @"mlb");
        expect(@"feed.esi primary", [[feed objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/dashboard?sport=mlb&lang=en&timeOffset=480");
        expect(@"feed.esi fallback", [[feed objectAtIndex:1] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/dashboard/build?sport=top&teams=6,17&games=");
        expect(@"feed.esi with no sport opens the NBA",
            [[[ESPNCandidatesForURLPreferring(home, nil) objectAtIndex:0] absoluteString] copy],
            @"http://www.espn.com/allsports/scorecenter/dashboard?sport=nba&lang=en&timeOffset=480");

        // The dead DNS name, if any build still dials it.
        expect(@"w88 host",
            [[[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://w88.m.espn.go.com/v1/sports"]) objectAtIndex:0] absoluteString] copy],
            @"http://www.espn.com/v1/sports");

        // Not ours: the app's own keyed API, images, story pages.
        expectPassThrough(@"api.espn.com", [NSURL URLWithString:
            @"http://api.espn.com/v1/sports?apikey=uwdsx56xd2grh4hjs3xmpbkw"]);
        expectPlainHTTP(@"a.espncdn.com logo",
            @"https://a.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500/kc.png&w=100",
            @"http://a.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500/kc.png&w=100");
        expectPassThrough(@"m.espn.com story", [NSURL URLWithString:
            @"https://m.espn.com/mobile/apps/reg/login"]);

        // Home: sport=top is 503 everywhere, so the second candidate is NFL.
        // This is the exact URL the device asked for on 2026-12-05.
        NSArray *top = ESPNCandidatesForURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events?sport=top&lang=en&timeOffset=480"]);
        expect(@"v3/events top primary", [[top objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=top&lang=en&timeOffset=480");
        expect(@"v3/events top fallback", [[top objectAtIndex:1] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=nfl&lang=en&timeOffset=480");
        if ([top count] == 1 + [ESPNTopFallbackLeagues() count])
            printf("ok   top probes %lu leagues after the dead slug\n",
                   (unsigned long)[ESPNTopFallbackLeagues() count]);
        else { printf("FAIL top probe has %lu candidates\n", (unsigned long)[top count]); failures++; }
        expect(@"top probe last league", [[top lastObject] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=eng.1&lang=en&timeOffset=480");

        // --- the cached-league shortcut -------------------------------------
        NSURL *topURL = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events?sport=top&lang=en&timeOffset=480"];

        NSArray *cached = ESPNCandidatesForURLPreferring(topURL, @"nba");
        expect(@"cached league goes first", [[cached objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=nba&lang=en&timeOffset=480");
        expect(@"cached walk keeps the rest behind it", [[cached lastObject] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=eng.1&lang=en&timeOffset=480");
        if ([cached count] == [ESPNTopFallbackLeagues() count])
            printf("ok   cached walk drops the dead slug (%lu candidates)\n",
                   (unsigned long)[cached count]);
        else { printf("FAIL cached walk has %lu candidates\n", (unsigned long)[cached count]); failures++; }

        int nbaSeen = 0;
        for (NSURL *u in cached) if ([ESPNLeagueInURL(u) isEqualToString:@"nba"]) nbaSeen++;
        if (nbaSeen == 1) printf("ok   cached league appears once\n");
        else { printf("FAIL cached league appears %d times\n", nbaSeen); failures++; }

        // A stale/unknown cache entry must not narrow the walk.
        NSArray *bogus = ESPNCandidatesForURLPreferring(topURL, @"curling");
        expect(@"unknown cached league -> full walk", [[bogus objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events?sport=top&lang=en&timeOffset=480");

        // Ten minutes, then it is forgotten.
        if (!ESPNTopCacheValid(0, 1000, kESPNTopLeagueTTL)) printf("ok   empty cache is invalid\n");
        else { printf("FAIL empty cache accepted\n"); failures++; }
        if (ESPNTopCacheValid(1000, 1000 + kESPNTopLeagueTTL - 1, kESPNTopLeagueTTL))
            printf("ok   cache valid at TTL-1s\n");
        else { printf("FAIL cache expired too early\n"); failures++; }
        if (!ESPNTopCacheValid(1000, 1000 + kESPNTopLeagueTTL + 1, kESPNTopLeagueTTL))
            printf("ok   cache expired past TTL\n");
        else { printf("FAIL cache never expires\n"); failures++; }
        if (!ESPNTopCacheValid(1000, 999, kESPNTopLeagueTTL))
            printf("ok   clock going backwards invalidates\n");
        else { printf("FAIL backwards clock accepted\n"); failures++; }

        expect(@"sport parsed out of a URL", ESPNLeagueInURL([NSURL URLWithString:
            @"http://www.espn.com/x/events?sport=college-football&lang=en"]), @"college-football");
        expectPlainHTTP(@"cdn image has no sport",
            @"https://a.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500/kc.png",
            @"http://a.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500/kc.png");

        // A real league must NOT get a fallback bolted on.
        NSArray *nfl = ESPNCandidatesForURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events?sport=nfl&lang=en"]);
        if ([nfl count] == 1) printf("ok   v3/events sport=nfl (single candidate)\n");
        else { printf("FAIL v3/events sport=nfl got %lu candidates\n", (unsigned long)[nfl count]); failures++; }

        // --- the headlines tab asks the dead slug too ------------------------
        NSURL *hlTop = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/headlines/build?sport=top&lang=en&timeOffset=480"];
        if (ESPNIsTopSlugURL(hlTop)) printf("ok   headlines sport=top is a probe\n");
        else { printf("FAIL headlines sport=top not detected\n"); failures++; }
        expect(@"headlines route key", ESPNTopRouteKey(hlTop), @"headlines");
        expect(@"events route key", ESPNTopRouteKey(topURL), @"events");

        NSArray *hlCandidates = ESPNCandidatesForURLPreferring(hlTop, @"nfl");
        expect(@"headlines warm goes straight to the league",
            [[hlCandidates objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/football/nfl/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");
        // The walk keeps every board's own category behind the league it
        // starts at, so a sport the seven leave empty still finds its news.
        NSString *premierNews =
            @"http://site.web.api.espn.com/apis/site/v2/sports/soccer/eng.1/news"
             "?region=us&lang=en&contentorigin=espn&limit=12";
        BOOL kept = NO;
        for (NSURL *candidate in hlCandidates)
            if ([[candidate absoluteString] isEqualToString:premierNews]) kept = YES;
        expect(@"headlines warm walk keeps the rest behind it",
            kept ? @"yes" : @"no", @"yes");

        NSArray *hlCold = ESPNCandidatesForURL(hlTop);
        expect(@"headlines cold starts at the first league, not the dead slug",
            [[hlCold objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/football/nfl/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");
        if ([hlCold count] == [ESPNTopFallbackCategories() count])
            printf("ok   headlines cold walk has every league\n");
        else { printf("FAIL headlines cold walk has %lu candidates\n",
                     (unsigned long)[hlCold count]); failures++; }

        // A real league on headlines gets no walk bolted on either.
        NSArray *hlNba = ESPNCandidatesForURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/headlines/build?sport=nba&lang=en"]);
        if ([hlNba count] == 1) printf("ok   headlines sport=nba (single candidate)\n");
        else { printf("FAIL headlines sport=nba got %lu candidates\n",
                     (unsigned long)[hlNba count]); failures++; }

        // --- STATS: the mobile box score -------------------------------------
        NSURL *gc = [NSURL URLWithString:
            @"http://m.espn.com/nba/gamecast?gameId=401909450&appsrc=sc&gcSection=boxscore&lang=en"];
        if (ESPNIsGamecastURL(gc)) printf("ok   m.espn gamecast detected\n");
        else { printf("FAIL gamecast not detected\n"); failures++; }
        expect(@"gamecast event id", ESPNGamecastEventID(gc), @"401909450");
        expect(@"gamecast league", ESPNGamecastLeague(gc), @"nba");
        expect(@"box score summary url", [ESPNBoxScoreJSONURL(gc) absoluteString],
            @"http://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909450");
        expect(@"nfl box score sport path", ESPNBoxScoreSportPath(@"nfl"), @"football/nfl");
        expectPassThrough(@"m.espn scoreboard is not a gamecast", [NSURL URLWithString:
            @"http://m.espn.com/nba/scoreboard"]);

        // RECAP is the same URL without gcSection; the two tabs must not render
        // the same page.
        NSURL *gcRecap = [NSURL URLWithString:
            @"http://m.espn.com/nba/gamecast?gameId=401909450&appsrc=sc&lang=en"];
        if (ESPNGamecastModeForURL(gcRecap) == ESPNGamecastRecap)
            printf("ok   gamecast without gcSection is the recap tab\n");
        else { printf("FAIL recap tab not detected\n"); failures++; }
        NSURL *gcStats = [NSURL URLWithString:
            @"http://m.espn.com/nba/gamecast?gameId=401909450&appsrc=sc&gcSection=boxscore"];
        if (ESPNGamecastModeForURL(gcStats) == ESPNGamecastBoxScore)
            printf("ok   gcSection=boxscore is the stats tab\n");
        else { printf("FAIL stats tab not detected\n"); failures++; }
        if (ESPNGamecastModeForURL([NSURL URLWithString:@"http://m.espn.com/nba/scoreboard"]) ==
            ESPNGamecastNone)
            printf("ok   non-gamecast URL is not a game page\n");
        else { printf("FAIL non-gamecast URL treated as a game page\n"); failures++; }

        // --- headlines: the live news list, not the frozen v3 payload ---------
        if (ESPNIsHeadlinesURL(hlTop)) printf("ok   headlines build detected\n");
        else { printf("FAIL headlines build not detected\n"); failures++; }
        NSArray *hlNews = ESPNCandidatesForURL(hlTop);
        expect(@"headlines top walks leagues as news",
            [[hlNews objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/football/nfl/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");
        if ([hlNews count] == [ESPNTopFallbackCategories() count])
            printf("ok   headlines top has one news URL per league\n");
        else { printf("FAIL headlines top has %lu candidates\n",
                     (unsigned long)[hlNews count]); failures++; }

        NSArray *hlNbaNews = ESPNCandidatesForURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/headlines/build?sport=nba&lang=en"]);
        expect(@"headlines nba goes to the nba news list",
            [[hlNbaNews objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/basketball/nba/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");

        NSArray *hlWarm = ESPNCandidatesForURLPreferring(hlTop, @"nba");
        expect(@"headlines warm starts at the cached league",
            [[hlWarm objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/basketball/nba/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");

        // Fixture naming, used by both the probe and the fixture server.
        expect(@"slug", ESPNSlugForURL(@"http://scores.espn.com/allsports/scorecenter/main?x=1"),
            @"scores-espn-com-allsports-scorecenter-main");

        // Images: a logo a busy edge dropped is retried on the other CDN name,
        // which serves the same /combiner/i path. Anything else is not ours.
        NSURL *logo = [NSURL URLWithString:
            @"https://a.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500-dark/scoreboard/gb.png&w=40"];
        expect(@"a logo is an image", ESPNIsImageURL(logo) ? @"yes" : @"no", @"yes");
        expect(@"its mirror is the other name", [ESPNMirroredImageURL(logo) absoluteString],
            @"https://i.espncdn.com/combiner/i?img=/i/teamlogos/nfl/500-dark/scoreboard/gb.png&w=40");
        expect(@"the mirror comes back the same way",
            [ESPNMirroredImageURL(ESPNMirroredImageURL(logo)) absoluteString],
            [logo absoluteString]);
        expect(@"an api route is not an image", ESPNIsImageURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/dashboard?sport=nfl"]) ? @"yes" : @"no", @"no");
        expect(@"the dead poster host is known", ESPNIsDeadImageHost([NSURL URLWithString:
            @"https://media.video-cdn.espn.com/images/2014/0904/a.jpg"]) ? @"yes" : @"no", @"yes");

        // Racing: the iPad asks standings and headlines with `sport=auto`,
        // which is its NASCAR Cup Series board; `racing/auto` and
        // `racing/nascar` answer 200 with 56 B, `racing/nascar-premier` does
        // (205 633 B of standings), and `racing/f1` is the F1 path.
        expect(@"racing standings goes to the site API",
            [ESPNStandingsAPIURL(@"auto", NO) absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/racing/nascar-premier/standings");
        expect(@"racing headlines goes to the site API",
            [ESPNHeadlinesNewsURL(@"auto") absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/racing/nascar-premier/news"
             "?region=us&lang=en&contentorigin=espn&limit=12");
        expect(@"f1 stands alone",
            [ESPNStandingsAPIURL(@"f1", NO) absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/racing/f1/standings");

        // Standings: the fourth tab's own page only says Sign In, so the site
        // API's standings are used, with the second host behind the first.
        NSURL *standings = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/standings/build?sport=nba&lang=en"];
        NSArray *st = ESPNCandidatesForURL(standings);
        expect(@"standings goes to the site API list", ([NSString stringWithFormat:@"%lu",
            (unsigned long)[st count]]), @"2");
        expect(@"standings first host", [[st objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/basketball/nba/standings");
        expect(@"standings second host", [[st objectAtIndex:1] absoluteString],
            @"http://site.web.api.espn.com/apis/v2/sports/basketball/nba/standings");

        // Videos: the 2014-15 Videos feed is replaced by the live clip list.
        NSArray *vidList = ESPNCandidatesForURL([NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/videos/build?sport=top&lang=en"]);
        expect(@"videos build goes to the live clip list",
            [[vidList objectAtIndex:0] absoluteString],
            @"http://content.core.api.espn.com/v1/video/clips?limit=12");

        // A tap on a video opens the m.espn.com page; it is rebuilt from the clip.
        NSURL *vidPage = [NSURL URLWithString:
            @"http://m.espn.com/general/video?vid=11459215&appsrc=sc&lang=en"];
        expect(@"video page is detected", ESPNIsVideoPageURL(vidPage) ? @"yes" : @"no", @"yes");
        expect(@"video page asks for the clip",
            [ESPNVideoClipAPIURL(vidPage) absoluteString],
            @"http://content.core.api.espn.com/v1/video/clips/11459215");

        // A tap on a story opens the m.espn.com story; it is rebuilt from the article.
        NSURL *storyPage = [NSURL URLWithString:
            @"http://m.espn.com/mobile/story?storyId=50677030&appsrc=sc&lang=en"];
        expect(@"story page is detected", ESPNIsStoryPageURL(storyPage) ? @"yes" : @"no", @"yes");
        expect(@"story page asks for the article",
            [ESPNStoryAPIURL(storyPage) absoluteString],
            @"http://content.core.api.espn.com/v1/sports/news/50677030");

        // RECAP and PREVIEW are one URL with no gcSection: the payload's state
        // has to say which tab this was, so the URL is only ever the recap tab.
        expect(@"gamecast without gcSection is the recap tab",
            ESPNGamecastModeForURL([NSURL URLWithString:
                @"http://m.espn.com/nba/gamecast?gameId=401909452&appsrc=sc"]) == ESPNGamecastRecap
                ? @"recap" : @"other", @"recap");

        // A day tapped east of UTC is asked a day back: ESPN's day is its own,
        // and its games carry gameDate at 00:00Z of the next UTC day.
        NSURL *dayURL = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261218&lang=en&timeOffset=480"];
        expect(@"the day asked is left as it is",
            [[ESPNCandidatesForURL(dayURL) objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261218&lang=en&timeOffset=480");
        // The board's own day is left alone: the app asks the events with the
        // board's day next, and that one is shifted -- once.
        NSURL *boardURL = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/dashboard"
             "?sport=nba&lang=en&timeOffset=480&date=20261218"];
        expect(@"a board's day is left alone",
            [[ESPNCandidatesForURL(boardURL) objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/dashboard"
             "?sport=nba&lang=en&timeOffset=480&date=20261218");
        NSURL *refreshURL = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&scope=current&update&date=20261218&lang=en&timeOffset=480"];
        expect(@"a refresh keeps the day it carries",
            [[ESPNCandidatesForURL(refreshURL) objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&scope=current&update&date=20261218&lang=en&timeOffset=480");
        NSURL *westURL = [NSURL URLWithString:
            @"http://scores.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261218&lang=en&timeOffset=-300"];
        expect(@"west of UTC the day is kept",
            [[ESPNCandidatesForURL(westURL) objectAtIndex:0] absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261218&lang=en&timeOffset=-300");
        // A date tapped is the phone's day, and ESPN's `date` is a US day: its
        // games carry gameDate at 00:00Z of the next UTC day, so east of UTC
        // they fall on the local day after it. The date asked is dialled a day
        // back, so the label's games are the ones played on its day.
        NSURL *dated = [NSURL URLWithString:
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261223&lang=en&timeOffset=480"];
        expect(@"the date asked is dialled a day back",
            [ESPNDateBackURL(dated) absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20261222&lang=en&timeOffset=480");
        expect(@"a date at the year's start goes to the day before",
            [ESPNDateBackURL([NSURL URLWithString:
                @"http://www.espn.com/allsports/scorecenter/v3/events"
                 "?sport=nba&date=20260101&lang=en&timeOffset=480"]) absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&date=20251231&lang=en&timeOffset=480");
        expect(@"a request with no date is left alone",
            [ESPNDateBackURL([NSURL URLWithString:
                @"http://www.espn.com/allsports/scorecenter/v3/events"
                 "?sport=nba&lang=en&timeOffset=480"]) absoluteString],
            @"http://www.espn.com/allsports/scorecenter/v3/events"
             "?sport=nba&lang=en&timeOffset=480");

        // Every board answers its own category: the app's group is ESPN's league
        // id, so a college board or a soccer board is not the one nearest it.
        expect(@"F1 is not NASCAR's standings",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/standings/build"
                "?sport=auto&groupId=6&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/racing/f1/standings");
        expect(@"NASCAR keeps its own",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/standings/build"
                "?sport=auto&groupId=2&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/racing/nascar-premier/standings");
        expect(@"the Premier League's own",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/standings/build"
                "?sport=soccer&groupId=700&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/soccer/eng.1/standings");
        expect(@"a college board is college football's",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/standings/build"
                "?sport=ncf&groupId=80&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/football/college-football/standings");
        expect(@"a league ESPN dropped keeps its sport's own",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/standings/build"
                "?sport=soccer&groupId=3905&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.api.espn.com/apis/v2/sports/soccer/eng.1/standings");
        expect(@"a board's headlines are its own",
            [[ESPNCandidatesForURL([NSURL URLWithString:
                @"http://scores.espn.com/allsports/scorecenter/headlines/build"
                "?sport=ncb&groupId=50&lang=en"]) objectAtIndex:0] absoluteString],
            @"http://site.web.api.espn.com/apis/site/v2/sports/basketball/"
             "mens-college-basketball/news?region=us&lang=en&contentorigin=espn&limit=12");

        // A gamecast page is not a video or a story, so it keeps its own route.
        NSURL *gamecastURL = [NSURL URLWithString:
            @"http://m.espn.com/nba/gamecast?gameId=401909450&gcSection=boxscore"];
        expect(@"gamecast is not a video page", ESPNIsVideoPageURL(gamecastURL) ? @"yes" : @"no", @"no");
        expect(@"gamecast is not a story page", ESPNIsStoryPageURL(gamecastURL) ? @"yes" : @"no", @"no");

        printf("\n%s (%d failure%s)\n", failures ? "FAILED" : "all good",
               failures, failures == 1 ? "" : "s");
        return failures ? 1 : 0;
    }
}
