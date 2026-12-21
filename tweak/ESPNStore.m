// The shared store. See ESPNStore.h for what it is for.
//
// Plist files, not a shared preferences domain: CFPreferences in the sandboxed
// app lands in its own container on this device (measured 2026-12-07: a value
// written to /var/mobile/Library/Preferences was read as unset by the app, and
// the same file in /var/mobile/Applications/<uuid>/Library/Preferences was read
// at once). Two places are therefore read and written, the app's container and
// the shared folder, and the newest copy wins: whichever of the two the sandbox
// lets a process reach, the other process still sees what it wrote. Every write
// is a whole file, so nothing is ever left half-written.

#import "ESPNStore.h"
#import "ESPNRouter.h"   // the league -> sport path map the site API uses

NSString *const kESPNStoreDomain = @"dev.kerthmfy.respn";

static NSString *sFile = nil;   // only the Mac tests set this

void ESPNStoreUseFile(NSString *path) {
    sFile = [path copy];
}

static NSString *ESPNStoreName(void) {
    return [kESPNStoreDomain stringByAppendingPathExtension:@"plist"];
}

// Is this process the app itself? Then its own container is the one to use, and
// it is reached by NSHomeDirectory(): a sandboxed app is home in its container.
static BOOL ESPNStoreIsApp(void) {
    NSString *bundle = [[NSBundle mainBundle] bundleIdentifier];
    if (![bundle isKindOfClass:[NSString class]]) return NO;
    if ([bundle isEqualToString:@"com.espn.ScoreCenter"]) return YES;
    return [bundle isEqualToString:@"com.espn.ScoreCenterXL"];
}

// Every file this process reads and writes. In the app: its own container, and
// the shared folder. In Settings: the shared folder, and one per ScoreCenter on
// the device, because that app is the only one that reads the store.
static NSArray *ESPNStoreFiles(void) {
    if (sFile) return [NSArray arrayWithObject:sFile];

    NSString *shared = [@"/var/mobile/Library/Preferences"
                        stringByAppendingPathComponent:ESPNStoreName()];
    if (ESPNStoreIsApp()) {
        return [NSArray arrayWithObjects:
                [[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences"]
                 stringByAppendingPathComponent:ESPNStoreName()],
                shared, nil];
    }

    NSMutableArray *out = [NSMutableArray arrayWithObject:shared];
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *root = @"/var/mobile/Applications";
    for (NSString *uuid in [files contentsOfDirectoryAtPath:root error:NULL]) {
        NSString *folder = [root stringByAppendingPathComponent:uuid];
        for (NSString *item in [files contentsOfDirectoryAtPath:folder error:NULL]) {
            if (![item hasSuffix:@".app"]) continue;
            if (![item isEqualToString:@"ScoreCenter.app"] &&
                ![item isEqualToString:@"ScoreCenterXL.app"]) continue;
            [out addObject:[[folder stringByAppendingPathComponent:@"Library/Preferences"]
                            stringByAppendingPathComponent:ESPNStoreName()]];
        }
    }
    return out;
}

// The newest copy, or an empty store: the app writes its own file, and Settings
// writes every one, so the freshest is what both have last agreed on.
static NSDictionary *ESPNStoreAll(void) {
    NSDictionary *newest = nil;
    NSDate *newestAt = nil;
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSString *path in ESPNStoreFiles()) {
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:path];
        if (![plist isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *attributes = [files attributesOfItemAtPath:path error:NULL];
        NSDate *at = [attributes objectForKey:NSFileModificationDate];
        if (newest && at && newestAt && [at compare:newestAt] != NSOrderedDescending)
            continue;
        newest = plist;
        newestAt = at;
    }
    return newest ? newest : [NSDictionary dictionary];
}

static void ESPNStoreWriteAll(NSDictionary *plist) {
    for (NSString *path in ESPNStoreFiles()) {
        NSString *folder = [path stringByDeletingLastPathComponent];
        // A write the sandbox refuses is not an error here: the other copy of
        // the store is written instead, and the newest copy is what is read.
        [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
        (void)[plist writeToFile:path atomically:YES];
    }
}

static void ESPNStoreWrite(NSString *key, id value) {
    NSMutableDictionary *plist =
        [NSMutableDictionary dictionaryWithDictionary:ESPNStoreAll()];
    if (value) [plist setObject:value forKey:key];
    else       [plist removeObjectForKey:key];
    ESPNStoreWriteAll(plist);
}

static id ESPNStoreCopy(NSString *key) {
    return [ESPNStoreAll() objectForKey:key];
}

static BOOL ESPNStoreBool(NSString *key, BOOL fallback) {
    id value = ESPNStoreCopy(key);
    if (![value isKindOfClass:[NSNumber class]]) return fallback;
    return [value boolValue];
}

// A dictionary value, or an empty one: every reader here wants to loop over it,
// and a nil would have to be checked at each call site instead.
static NSDictionary *ESPNStoreDictionary(NSString *key) {
    id value = ESPNStoreCopy(key);
    return [value isKindOfClass:[NSDictionary class]] ? value : [NSDictionary dictionary];
}

#pragma mark - the leagues

// The drawer's Sports section is the app's own list, and its row for a sport is
// the app's own too: the six it lists are at its top level, and every other
// sport it knows is one tap deeper, inside its "More Sports" group. `hoist` is
// the name that row carries there (measured on the iPad, 2026-12-07: the WNBA
// is `WNBA`, the two college boards `NCAAF All FBS (D1-A)` and `NCAAM All
// D1`, the Premier League `English PL`, LaLiga `Spanish LALIGA`), and it is
// empty for the six the section already carries.
static NSDictionary *ESPNLeagueEntry(NSString *slug, NSString *title,
                                     NSString *drawer, NSString *hoist, BOOL teams) {
    return [NSDictionary dictionaryWithObjectsAndKeys:
            slug, @"slug",
            title, @"title",
            (drawer ?: @""), @"drawer",
            (hoist ?: @""), @"hoist",
            [NSNumber numberWithBool:teams], @"teams",
            nil];
}

// Most likely in season first, which is the order the Home walk tries them in.
// `teams` is NO for the two that are ranked by driver: measured 2026-12-07,
// racing/nascar-premier/teams answers 302 with a 302 B body where every team
// league answers a list, so there is no team to pick for them.
static NSArray *ESPNLeagueTable(void) {
    static NSArray *table = nil;
    if (table) return table;
    table = [[NSArray alloc] initWithObjects:
             ESPNLeagueEntry(@"nfl",   @"NFL",            @"NFL",    @"",       YES),
             ESPNLeagueEntry(@"nba",   @"NBA",            @"NBA",    @"",       YES),
             ESPNLeagueEntry(@"nhl",   @"NHL",            @"NHL",    @"",       YES),
             ESPNLeagueEntry(@"ncaaf", @"NCAAF",          @"",       @"NCAAF All FBS (D1-A)", YES),
             ESPNLeagueEntry(@"ncaam", @"NCAAM",          @"",       @"NCAAM All D1", YES),
             ESPNLeagueEntry(@"wnba",  @"WNBA",           @"",       @"WNBA",   YES),
             ESPNLeagueEntry(@"mlb",   @"MLB",            @"MLB",    @"",       YES),
             ESPNLeagueEntry(@"mls",   @"MLS",            @"",       @"MLS",    YES),
             ESPNLeagueEntry(@"eng.1", @"Premier League", @"",       @"English PL", YES),
             ESPNLeagueEntry(@"esp.1", @"LaLiga",         @"",       @"Spanish LALIGA", YES),
             // The app's own name for its NASCAR board is `sport=auto`; the
             // drawer lists it as NASCAR.
             ESPNLeagueEntry(@"auto",  @"NASCAR",         @"NASCAR", @"",       NO),
             ESPNLeagueEntry(@"f1",    @"Formula 1",      @"",       @"Formula 1", NO),
             nil];
    return table;
}

static NSDictionary *ESPNLeagueRow(NSString *slug) {
    if (![slug length]) return nil;
    for (NSDictionary *row in ESPNLeagueTable())
        if ([[row objectForKey:@"slug"] isEqualToString:slug]) return row;
    return nil;
}

NSArray *ESPNLeagues(void) {
    return ESPNLeagueTable();
}

NSString *ESPNLeagueTitle(NSString *slug) {
    return [ESPNLeagueRow(slug) objectForKey:@"title"];
}

NSString *ESPNLeagueDrawerTitle(NSString *slug) {
    NSString *drawer = [ESPNLeagueRow(slug) objectForKey:@"drawer"];
    return [drawer length] ? drawer : nil;
}

NSString *ESPNLeagueForDrawerTitle(NSString *title) {
    if (![title length]) return nil;
    for (NSDictionary *row in ESPNLeagueTable()) {
        NSString *drawer = [row objectForKey:@"drawer"];
        if (![drawer length]) continue;
        if ([drawer caseInsensitiveCompare:title] == NSOrderedSame)
            return [row objectForKey:@"slug"];
    }
    return nil;
}

NSString *ESPNLeagueSportPath(NSString *slug) {
    if (![slug length]) return nil;
    return ESPNSportPathForLeague(slug);
}

BOOL ESPNLeaguePicksTeams(NSString *slug) {
    NSDictionary *row = ESPNLeagueRow(slug);
    if (!row) return NO;
    return [[row objectForKey:@"teams"] boolValue];
}

// The drawer's own name for the sport where it has one (the app calls its auto
// board NASCAR), and the league's name where it has none: the WNBA, the college
// boards and the two soccer leagues are boards without a row of their own.
NSString *ESPNLeagueMenuTitle(NSString *slug) {
    NSString *drawer = ESPNLeagueDrawerTitle(slug);
    if ([drawer length]) return drawer;
    return ESPNLeagueTitle(slug);
}

// The rows every league gets in the drawer, as {title, hoist}: the name the
// Sports section shows, and the name the app's own row for that sport carries
// inside its "More Sports" group (empty for the six the section already has).
NSArray *ESPNMenuLeagueRows(void) {
    static NSArray *out = nil;
    if (out) return out;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *row in ESPNLeagueTable()) {
        NSString *title = ESPNLeagueMenuTitle([row objectForKey:@"slug"]);
        if (![title length]) continue;
        [rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                         title, @"title",
                         ([row objectForKey:@"hoist"] ?: @""), @"hoist", nil]];
    }
    out = [rows copy];
    return out;
}

#pragma mark - favourites

NSDictionary *ESPNFavourites(void) {
    static NSString *const key = @"favorites";
    return ESPNStoreDictionary(key);
}

static NSString *ESPNFavouriteKey(NSString *slug, NSString *teamId) {
    return [NSString stringWithFormat:@"%@:%@", slug, teamId];
}

BOOL ESPNFavouriteContains(NSString *slug, NSString *teamId) {
    if (![slug length] || ![teamId length]) return NO;
    return ([ESPNFavourites() objectForKey:ESPNFavouriteKey(slug, teamId)] != nil);
}

void ESPNFavouriteToggle(NSString *slug, NSString *teamId,
                         NSString *abbreviation, NSString *name) {
    if (![slug length] || ![teamId length]) return;
    static NSString *const key = @"favorites";
    NSMutableDictionary *favourites =
        [NSMutableDictionary dictionaryWithDictionary:ESPNFavourites()];
    NSString *slot = ESPNFavouriteKey(slug, teamId);
    if ([favourites objectForKey:slot]) {
        [favourites removeObjectForKey:slot];
    } else {
        [favourites setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                               slug, @"league",
                               teamId, @"id",
                               (abbreviation ?: @""), @"abbr",
                               (name ?: @""), @"name",
                               [NSDate date], @"at",
                               nil]
                       forKey:slot];
    }
    ESPNStoreWrite(key, favourites);
}

static NSInteger ESPNCompareTeamNames(id a, id b, void *context) {
    return [[a objectForKey:@"name"] caseInsensitiveCompare:[b objectForKey:@"name"]];
}

NSArray *ESPNFavouriteTeams(NSString *slug) {
    NSMutableArray *out = [NSMutableArray array];
    NSDictionary *favourites = ESPNFavourites();
    for (NSString *slot in favourites) {
        NSDictionary *entry = [favourites objectForKey:slot];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        if (![[entry objectForKey:@"league"] isEqualToString:slug]) continue;
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        ([entry objectForKey:@"id"] ?: @""), @"id",
                        ([entry objectForKey:@"abbr"] ?: @""), @"abbreviation",
                        ([entry objectForKey:@"name"] ?: @""), @"name",
                        nil]];
    }
    return [out sortedArrayUsingFunction:ESPNCompareTeamNames context:NULL];
}

NSArray *ESPNFavouriteLeagues(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *row in ESPNLeagueTable()) {
        NSString *slug = [row objectForKey:@"slug"];
        if ([ESPNFavouriteTeams(slug) count]) [out addObject:slug];
    }
    return out;
}

NSInteger ESPNFavouriteCount(void) {
    return (NSInteger)[[ESPNFavourites() allKeys] count];
}

#pragma mark - alerts

BOOL ESPNStartAlertsEnabled(void) {
    return ESPNStoreBool(@"startAlerts", YES);
}

BOOL ESPNFinalAlertsEnabled(void) {
    return ESPNStoreBool(@"finalAlerts", YES);
}

BOOL ESPNAnyAlertsEnabled(void) {
    return (ESPNStartAlertsEnabled() || ESPNFinalAlertsEnabled());
}

void ESPNSetStartAlertsEnabled(BOOL on) {
    ESPNStoreWrite(@"startAlerts", [NSNumber numberWithBool:on]);
}

void ESPNSetFinalAlertsEnabled(BOOL on) {
    ESPNStoreWrite(@"finalAlerts", [NSNumber numberWithBool:on]);
}

// Ten checks a minute would be a request every six seconds, and a quarter of an
// hour would miss a whole game; both ends are held to a sane check.
double ESPNCheckInterval(void) {
    id value = ESPNStoreCopy(@"checkInterval");
    if (![value isKindOfClass:[NSNumber class]]) return 60.0;
    double seconds = [value doubleValue];
    if (seconds < 15.0 || seconds > 3600.0) return 60.0;
    return seconds;
}

void ESPNSetCheckInterval(double seconds) {
    if (seconds < 15.0 || seconds > 3600.0) return;
    ESPNStoreWrite(@"checkInterval", [NSNumber numberWithDouble:seconds]);
}

NSArray *ESPNCheckIntervalChoices(void) {
    return [NSArray arrayWithObjects:
            [NSNumber numberWithDouble:30.0],
            [NSNumber numberWithDouble:60.0],
            [NSNumber numberWithDouble:120.0],
            [NSNumber numberWithDouble:300.0],
            nil];
}

#pragma mark - the day the date strip follows

// `espn` is ESPN's own day (a US day) and `device` is the day where the phone
// is. ESPN's `date=` is a US day, so east of UTC a day tapped is answered a
// day late (measured on the iPhone on 2026-12-22: the label DEC 21 asked
// date=20261222, whose games carry gameDate 2026-12-22 -- 8:00 AM on the 22nd
// there). The device's day asks one day further back than that.
NSString *ESPNDayFollow(void) {
    id value = ESPNStoreCopy(@"dayFollow");
    if (![value isKindOfClass:[NSString class]]) return @"espn";
    if ([value isEqualToString:@"device"]) return @"device";
    return @"espn";
}

void ESPNSetDayFollow(NSString *value) {
    if ([value isEqualToString:@"device"] || [value isEqualToString:@"espn"])
        ESPNStoreWrite(@"dayFollow", value);
}

NSArray *ESPNDayFollowChoices(void) {
    return [NSArray arrayWithObjects:
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"espn", @"value", @"ESPN's day (US)", @"title", nil],
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"device", @"value", @"This device's day", @"title", nil],
            nil];
}

#pragma mark - the board the iPad opens on

NSString *ESPNDefaultSport(void) {
    id value = ESPNStoreCopy(@"defaultSport");
    if (![value isKindOfClass:[NSString class]]) return @"nba";
    if (![ESPNLeagueTitle(value) length]) return @"nba";
    return value;
}

void ESPNSetDefaultSport(NSString *slug) {
    if (![ESPNLeagueTitle(slug) length]) return;
    ESPNStoreWrite(@"defaultSport", slug);
}

#pragma mark - the test notice

BOOL ESPNTestNoticeDue(void) {
    return ESPNStoreBool(@"testNotice", NO);
}

void ESPNSetTestNoticeDue(BOOL due) {
    ESPNStoreWrite(@"testNotice", due ? [NSNumber numberWithBool:YES] : nil);
}

#pragma mark - what has been announced

NSString *ESPNNoticeKey(NSString *kind, NSString *eventId) {
    return [NSString stringWithFormat:@"%@:%@", kind, eventId];
}

NSDictionary *ESPNSeenNotices(void) {
    return ESPNStoreDictionary(@"seen");
}

BOOL ESPNNoticeWasSeen(NSString *kind, NSString *eventId) {
    if (![eventId length]) return YES;   // no way to tell it apart: post nothing
    return ([ESPNSeenNotices() objectForKey:ESPNNoticeKey(kind, eventId)] != nil);
}

void ESPNMarkNoticeSeen(NSString *kind, NSString *eventId) {
    if (![kind length] || ![eventId length]) return;
    NSMutableDictionary *seen =
        [NSMutableDictionary dictionaryWithDictionary:ESPNSeenNotices()];
    [seen setObject:[NSDate date] forKey:ESPNNoticeKey(kind, eventId)];
    ESPNStoreWrite(@"seen", seen);
    ESPNPruneSeenNotices();
}

// A week of games is a few hundred keys at most. The record is pruned rather
// than kept for ever: a 2011 device has a few hundred megabytes free.
void ESPNPruneSeenNoticesAt(double now) {
    NSMutableDictionary *seen =
        [NSMutableDictionary dictionaryWithDictionary:ESPNSeenNotices()];
    BOOL dropped = NO;
    for (NSString *key in [seen allKeys]) {
        id at = [seen objectForKey:key];
        if (![at isKindOfClass:[NSDate class]]) { [seen removeObjectForKey:key]; dropped = YES; continue; }
        if (now - [(NSDate *)at timeIntervalSinceReferenceDate] <= 7.0 * 24.0 * 3600.0) continue;
        [seen removeObjectForKey:key];
        dropped = YES;
    }
    if (dropped) ESPNStoreWrite(@"seen", seen);
}

void ESPNPruneSeenNotices(void) {
    ESPNPruneSeenNoticesAt([NSDate timeIntervalSinceReferenceDate]);
}

NSDictionary *ESPNScheduledStarts(void) {
    return ESPNStoreDictionary(@"scheduledStarts");
}

void ESPNScheduleStart(NSString *eventId, NSString *isoDate) {
    if (![eventId length] || ![isoDate length]) return;
    NSMutableDictionary *starts =
        [NSMutableDictionary dictionaryWithDictionary:ESPNScheduledStarts()];
    [starts setObject:isoDate forKey:eventId];
    ESPNStoreWrite(@"scheduledStarts", starts);
}

void ESPNUnscheduleStart(NSString *eventId) {
    if (![eventId length]) return;
    NSMutableDictionary *starts =
        [NSMutableDictionary dictionaryWithDictionary:ESPNScheduledStarts()];
    if (![starts objectForKey:eventId]) return;
    [starts removeObjectForKey:eventId];
    ESPNStoreWrite(@"scheduledStarts", starts);
}

#pragma mark - the team list last read

NSDictionary *ESPNCachedTeams(NSString *slug) {
    if (![slug length]) return nil;
    id entry = [ESPNStoreDictionary(@"teamsCache") objectForKey:slug];
    if (![entry isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *teams = [entry objectForKey:@"teams"];
    if (![teams isKindOfClass:[NSArray class]]) return nil;
    return entry;
}

void ESPNCacheTeams(NSString *slug, NSArray *teams) {
    if (![slug length] || ![teams isKindOfClass:[NSArray class]]) return;
    NSMutableDictionary *cache =
        [NSMutableDictionary dictionaryWithDictionary:ESPNStoreDictionary(@"teamsCache")];
    [cache setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                      [NSDate date], @"at", teams, @"teams", nil]
              forKey:slug];
    ESPNStoreWrite(@"teamsCache", cache);
}
