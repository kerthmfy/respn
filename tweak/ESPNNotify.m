// Reading ESPN's feeds and deciding what to announce. See ESPNNotify.h.
//
// Nothing here touches the network or the device: it takes the bytes a fetch
// returned and answers what to post, which is what makes it testable on the Mac.

#import "ESPNNotify.h"

#pragma mark - reading the payloads

static id ESPNJSON(NSData *json) {
    if (![json length]) return nil;
    return [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
}

static NSString *ESPNText(id value) {
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

// `dict.key` when it is a string. Nil for anything else: a missing key, a
// number, an array. Every caller wants a string or nothing.
static NSString *ESPNKey(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    return ESPNText([(NSDictionary *)dict objectForKey:key]);
}

static NSDictionary *ESPNDict(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    id value = [(NSDictionary *)dict objectForKey:key];
    return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

static NSArray *ESPNList(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    id value = [(NSDictionary *)dict objectForKey:key];
    return [value isKindOfClass:[NSArray class]] ? value : nil;
}

// The first group of a `sports`/`leagues` envelope, which is what every teams
// payload is: one sport, one league, then the list.
static NSDictionary *ESPNFirstLeague(id root) {
    NSArray *sports = ESPNList(root, @"sports");
    NSDictionary *sport = [sports count] ? [sports objectAtIndex:0] : nil;
    NSArray *leagues = ESPNList(sport, @"leagues");
    return [leagues count] ? [leagues objectAtIndex:0] : nil;
}

NSDate *ESPNDateFromISO(NSString *text) {
    if (![text isKindOfClass:[NSString class]] || ![text length]) return nil;
    // Two shapes are in the feeds: with the seconds and without them. Both are
    // read as UTC: the trailing Z is the zone, not the device's own.
    static NSDateFormatter *minuteForm = nil;
    static NSDateFormatter *secondForm = nil;
    if (!minuteForm) {
        NSTimeZone *utc = [NSTimeZone timeZoneForSecondsFromGMT:0];
        NSLocale *posix = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        minuteForm = [[NSDateFormatter alloc] init];
        [minuteForm setLocale:posix];
        [minuteForm setTimeZone:utc];
        [minuteForm setDateFormat:@"yyyy-MM-dd'T'HH:mm'Z'"];
        secondForm = [[NSDateFormatter alloc] init];
        [secondForm setLocale:posix];
        [secondForm setTimeZone:utc];
        [secondForm setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss'Z'"];
    }
    NSDate *date = [minuteForm dateFromString:text];
    if (!date) date = [secondForm dateFromString:text];
    return date;
}

#pragma mark - the routes

NSString *const kESPNFeedUserAgent =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
     "AppleWebKit/605.1.15 (KHTML, like Gecko) "
     "Version/17.0 Safari/605.1.15";

static NSURL *ESPNSportAPIURL(NSString *slug, NSString *tail) {
    NSString *sport = ESPNLeagueSportPath(slug);
    if (![sport length]) return nil;
    return [NSURL URLWithString:[NSString stringWithFormat:
        @"http://site.web.api.espn.com/apis/site/v2/sports/%@/%@", sport, tail]];
}

NSURL *ESPNTeamsAPIURL(NSString *slug) {
    return ESPNSportAPIURL(slug, @"teams?limit=1000");
}

NSURL *ESPNTeamAPIURL(NSString *slug, NSString *teamId) {
    if (![teamId length]) return nil;
    return ESPNSportAPIURL(slug, [NSString stringWithFormat:@"teams/%@", teamId]);
}

NSURL *ESPNScoreboardAPIURL(NSString *slug) {
    return ESPNSportAPIURL(slug, @"scoreboard");
}

#pragma mark - a league's teams

static NSInteger ESPNCompareTeams(id a, id b, void *context) {
    return [[a objectForKey:@"name"] caseInsensitiveCompare:[b objectForKey:@"name"]];
}

NSArray *ESPNTeamsInPayload(NSData *json) {
    NSDictionary *league = ESPNFirstLeague(ESPNJSON(json));
    NSArray *teams = ESPNList(league, @"teams");
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:[teams count]];
    for (id entry in teams) {
        // Each element wraps the team: {"team": {...}}. A bare team dictionary
        // is taken as it is, so a change of shape does not empty the list.
        NSDictionary *team = ESPNDict(entry, @"team");
        if (!team && [entry isKindOfClass:[NSDictionary class]]) team = entry;
        NSString *teamId = ESPNKey(team, @"id");
        if (![teamId length]) continue;
        NSString *name = ESPNKey(team, @"displayName");
        if (![name length]) name = ESPNKey(team, @"shortDisplayName");
        if (![name length]) name = ESPNKey(team, @"name");
        NSString *abbreviation = ESPNKey(team, @"abbreviation");
        if (![abbreviation length]) abbreviation = name;
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        teamId, @"id",
                        (abbreviation ?: @""), @"abbreviation",
                        (name ?: @""), @"name",
                        nil]];
    }
    return [out sortedArrayUsingFunction:ESPNCompareTeams context:NULL];
}

#pragma mark - a team's next game

NSDictionary *ESPNNextGameInTeamPayload(NSData *json, NSString *slug) {
    NSDictionary *team = ESPNDict(ESPNJSON(json), @"team");
    // The team's own next game, as the teams feed reports it: one entry, with
    // its own id and start time. Nothing else in the feed carries a future one.
    NSArray *events = ESPNList(team, @"nextEvent");
    NSDictionary *game = [events count] ? [events objectAtIndex:0] : nil;
    NSString *event = ESPNKey(game, @"id");
    NSString *start = ESPNKey(game, @"date");
    NSDate *fire = ESPNDateFromISO(start);
    if (![event length] || !fire) return nil;
    NSString *text = ESPNKey(game, @"shortName");
    if (![text length]) text = ESPNKey(game, @"name");
    if (![text length]) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:
            event, @"event",
            (slug ?: @""), @"league",
            start, @"start",
            text, @"text",
            nil];
}

#pragma mark - the board

// Away first, then home, matching the score header the app itself draws. The
// payload always lists the home side first.
static NSArray *ESPNOrderedCompetitors(NSArray *competitors) {
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:[competitors count]];
    NSArray *sides = [NSArray arrayWithObjects:@"away", @"home", nil];
    for (NSString *side in sides) {
        for (id entry in competitors) {
            NSString *where = ESPNKey(entry, @"homeAway");
            if (![where length]) continue;
            if ([where caseInsensitiveCompare:side] != NSOrderedSame) continue;
            [out addObject:entry];
        }
    }
    for (id entry in competitors)
        if (![out containsObject:entry]) [out addObject:entry];
    return out;
}

static NSString *ESPNAbbreviation(id competitor) {
    NSDictionary *team = ESPNDict(competitor, @"team");
    NSString *abbr = ESPNKey(team, @"abbreviation");
    if (![abbr length]) abbr = ESPNKey(team, @"shortDisplayName");
    if (![abbr length]) abbr = ESPNKey(team, @"displayName");
    return abbr;
}

static NSString *ESPNScorelineText(NSArray *competitors, NSString *state) {
    NSMutableArray *names = [NSMutableArray array];
    NSMutableArray *scored = [NSMutableArray array];
    for (id competitor in ESPNOrderedCompetitors(competitors)) {
        NSString *abbr = ESPNAbbreviation(competitor);
        if (![abbr length]) continue;
        [names addObject:abbr];
        NSString *score = ESPNKey(competitor, @"score");
        if ([score length])
            [scored addObject:[NSString stringWithFormat:@"%@ %@", abbr, score]];
    }
    BOOL final = ([state caseInsensitiveCompare:@"post"] == NSOrderedSame);
    if (final && [scored count] == [names count] && [scored count])
        return [NSString stringWithFormat:@"Final: %@", [scored componentsJoinedByString:@", "]];
    if ([names count] == 2)
        return [NSString stringWithFormat:@"%@ @ %@", [names objectAtIndex:0],
                                          [names objectAtIndex:1]];
    if ([names count]) return [names componentsJoinedByString:@" @ "];
    return nil;
}

NSArray *ESPNFavouriteGamesInScoreboard(NSData *json, NSString *slug, NSSet *teamIds) {
    if (![teamIds count]) return [NSArray array];
    NSArray *events = ESPNList(ESPNJSON(json), @"events");
    NSMutableArray *out = [NSMutableArray array];
    for (id event in events) {
        if (![event isKindOfClass:[NSDictionary class]]) continue;
        NSArray *competitions = ESPNList(event, @"competitions");
        NSDictionary *competition = [competitions count] ? [competitions objectAtIndex:0] : nil;
        NSArray *competitors = ESPNList(competition, @"competitors");

        BOOL followed = NO;
        for (id competitor in competitors) {
            NSString *teamId = ESPNKey(ESPNDict(competitor, @"team"), @"id");
            if (![teamId length]) continue;
            if (![teamIds containsObject:teamId]) continue;
            followed = YES;
            break;
        }
        if (!followed) continue;

        NSString *eventId = ESPNKey(event, @"id");
        if (![eventId length]) continue;
        NSString *state = ESPNKey(ESPNDict(ESPNDict(event, @"status"), @"type"), @"state");
        if (![state length]) state = @"pre";
        NSString *text = ESPNScorelineText(competitors, state);
        if (![text length]) continue;
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        eventId, @"event",
                        (slug ?: @""), @"league",
                        state, @"state",
                        (ESPNKey(event, @"date") ?: @""), @"start",
                        text, @"text",
                        nil]];
    }
    return out;
}

#pragma mark - what to post

NSArray *ESPNPlanFinals(NSArray *games, NSDictionary *seen) {
    NSMutableArray *out = [NSMutableArray array];
    for (id game in games) {
        NSString *state = ESPNKey(game, @"state");
        if ([state caseInsensitiveCompare:@"post"] != NSOrderedSame) continue;
        NSString *event = ESPNKey(game, @"event");
        NSString *text = ESPNKey(game, @"text");
        if (![event length] || ![text length]) continue;
        // A final is announced once, however many checks see it.
        if (seen && [seen objectForKey:ESPNNoticeKey(@"final", event)]) continue;
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        @"final", @"kind", event, @"event", text, @"text", nil]];
    }
    return out;
}

// The game starts are handed to iOS, which keeps them itself: a start queued
// while the app is open is still delivered by the device with the app closed.
// What is queued is remembered by event, so the same game is never queued twice,
// and one that moved is withdrawn and queued again at its new time.
NSDictionary *ESPNPlanSchedules(NSArray *nextGames, NSDictionary *scheduled, double now) {
    NSMutableArray *schedule = [NSMutableArray array];
    NSMutableArray *cancel = [NSMutableArray array];
    NSMutableDictionary *incoming = [NSMutableDictionary dictionary];

    for (id game in nextGames) {
        NSString *event = ESPNKey(game, @"event");
        NSString *start = ESPNKey(game, @"start");
        if (![event length] || ![start length]) continue;
        [incoming setObject:start forKey:event];
        NSDate *fire = ESPNDateFromISO(start);
        if (!fire) continue;
        if ([fire timeIntervalSinceReferenceDate] <= now) continue;   // under way
        NSString *queued = [scheduled objectForKey:event];
        if ([queued isEqualToString:start]) continue;                 // queued already
        if ([queued length]) [cancel addObject:event];                 // moved: replace
        [schedule addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                             event, @"event",
                             (ESPNKey(game, @"text") ?: @""), @"text",
                             fire, @"fire",
                             start, @"start",
                             nil]];
    }

    for (NSString *event in scheduled) {
        id queued = [scheduled objectForKey:event];
        if (![queued isKindOfClass:[NSString class]]) { [cancel addObject:event]; continue; }
        NSString *start = [incoming objectForKey:event];
        if (![start length]) { [cancel addObject:event]; continue; }   // game is gone
        if (![start isEqualToString:queued]) continue;                // already cancelled
        // A queued notice whose time is a minute past has already been handed
        // over by the device: forging it keeps the bookkeeping straight.
        NSDate *fire = ESPNDateFromISO(start);
        if (!fire) { [cancel addObject:event]; continue; }
        if ([fire timeIntervalSinceReferenceDate] < now - 60.0) [cancel addObject:event];
    }

    return [NSDictionary dictionaryWithObjectsAndKeys:
            schedule, @"schedule", cancel, @"cancel", nil];
}
