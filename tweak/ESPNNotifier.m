// The alerts themselves. See ESPNNotifier.h for what they are and are not.
//
// Two passes, at two rates: the board is checked every ESPNCheckInterval (a
// minute by default) for finals, and each favourite's next game is asked about
// every ten minutes, because a schedule moves about once a day and costs one
// request per team. Both read the store, so the Settings page's switches apply
// at the next tick without either process telling the other anything.

#import <UIKit/UIKit.h>
#import "ESPNNotifier.h"
#import "ESPNStore.h"
#import "ESPNNotify.h"

// The routes' user agent comes from ESPNNotify.h: a desktop one, which the
// teams and scoreboard routes accept where the app's own is refused.

// How often the timer looks at the clock. The checks themselves run at the
// interval the user picked, so this only bounds how late one can start.
static const double kNoticeTick = 5.0;
// A game's next match moves about once a day; one request per favourite team.
static const double kNoticeScheduleEvery = 600.0;
// The first check is held back a little, so it does not race the app's own
// board (a cold start asks for its first board about four seconds in).
static const double kNoticeFirstCheck = 10.0;

static NSString *sHandledKey = nil;
static double sNextScores = 0.0;
static double sNextSchedule = 0.0;
static BOOL sBusy = NO;

#pragma mark - the log

// One JSON line per fetch and per notice, next to the app in
// `Documents/espn-notice.jsonl`, so a run can be read back over ssh.
static NSString *ESPNNoticeQuoted(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return @"null";
    NSMutableString *out = [NSMutableString stringWithCapacity:[text length] + 8];
    [out appendString:@"\""];
    NSUInteger length = [text length];
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [text characterAtIndex:i];
        switch (c) {
            case '"':  [out appendString:@"\\\""]; break;
            case '\\': [out appendString:@"\\\\"]; break;
            case '\n': [out appendString:@"\\n"];  break;
            case '\r': [out appendString:@"\\r"];  break;
            case '\t': [out appendString:@"\\t"];  break;
            default:
                if (c < 0x20) [out appendFormat:@"\\u%04x", c];
                else          [out appendFormat:@"%C", c];
        }
    }
    [out appendString:@"\""];
    return out;
}

static void ESPNNoticeLog(NSString *what, NSString *detail, NSInteger status) {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                                                          NSUserDomainMask, YES) lastObject];
    if (![docs length]) return;
    NSString *path = [docs stringByAppendingPathComponent:@"espn-notice.jsonl"];
    NSString *line = [NSString stringWithFormat:@"{\"t\":%.3f,\"what\":%@,\"detail\":%@,\"s\":%ld}\n",
                      [NSDate timeIntervalSinceReferenceDate],
                      ESPNNoticeQuoted(what), ESPNNoticeQuoted(detail), (long)status];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    FILE *file = fopen([path fileSystemRepresentation], "a");
    if (!file) return;
    fwrite([data bytes], 1, [data length], file);
    fclose(file);
}

#pragma mark - the device's own queue

static void ESPNPost(NSString *text, NSString *kind, NSString *event, NSDate *fire) {
    if (![text length] || ![kind length] || ![event length]) return;
    UILocalNotification *note = [[UILocalNotification alloc] init];
    note.alertBody = text;
    note.soundName = UILocalNotificationDefaultSoundName;
    note.userInfo = [NSDictionary dictionaryWithObjectsAndKeys:
                     kind, @"respn", event, @"event", nil];

    UIApplication *app = [UIApplication sharedApplication];
    if (fire) {
        note.fireDate = fire;
        note.timeZone = [NSTimeZone defaultTimeZone];
        [app scheduleLocalNotification:note];
        ESPNNoticeLog(@"queued", text, 0);
    } else {
        [app presentLocalNotificationNow:note];
        ESPNNoticeLog(@"posted", text, 0);
    }
}

// Only this tweak's own notices are touched: the app's are left alone, and
// another app's queue is not even in reach from here.
static void ESPNWithdrawStarts(NSString *eventId, BOOL onlyThisEvent) {
    UIApplication *app = [UIApplication sharedApplication];
    NSArray *queued = [app scheduledLocalNotifications];
    NSUInteger count = 0;
    for (UILocalNotification *note in queued) {
        NSDictionary *info = [note userInfo];
        if (![[info objectForKey:@"respn"] isEqualToString:@"start"]) continue;
        if (onlyThisEvent && ![[info objectForKey:@"event"] isEqualToString:eventId]) continue;
        [app cancelLocalNotification:note];
        count++;
    }
    if (!count) return;
    if (onlyThisEvent) {
        ESPNNoticeLog(@"withdrawn", eventId, 0);
        return;
    }
    ESPNNoticeLog(@"withdrawn", [NSString stringWithFormat:@"%lu start%@",
        (unsigned long)count, (count == 1) ? @"" : @"s"], 0);
}

static void ESPNWithdrawStart(NSString *eventId) {
    ESPNWithdrawStarts(eventId, YES);
}

static void ESPNWithdrawAllStarts(void) {
    ESPNWithdrawStarts(nil, NO);
}

#pragma mark - the fetch

// One request of the tweak's own, marked with the dylib's handled key so the
// URL protocol that dylib installs passes it straight through.
static NSData *ESPNFetch(NSURL *url, NSTimeInterval timeout) {
    if (!url) return nil;
    NSMutableURLRequest *request =
        [NSMutableURLRequest requestWithURL:url
                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                            timeoutInterval:timeout];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:kESPNFeedUserAgent forHTTPHeaderField:@"User-Agent"];
    if ([sHandledKey length])
        [NSURLProtocol setProperty:@YES forKey:sHandledKey inRequest:request];

    NSHTTPURLResponse *response = nil;
    NSError *error = nil;
    NSData *body = [NSURLConnection sendSynchronousRequest:request
                                         returningResponse:&response
                                                     error:&error];
    NSInteger status = 0;
    if ([response isKindOfClass:[NSHTTPURLResponse class]])
        status = [(NSHTTPURLResponse *)response statusCode];
    ESPNNoticeLog(@"fetch", [url absoluteString], status);
    if (status >= 400 || ![body length]) return nil;
    return body;
}

#pragma mark - the two passes

@interface ESPNNotifier ()
+ (void)tick:(NSTimer *)timer;
+ (void)deliverGames:(NSArray *)games nextGames:(NSArray *)nextGames
              missed:(NSUInteger)missed;
@end

@implementation ESPNNotifier

+ (void)startWithHandledKey:(NSString *)handledKey {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    sHandledKey = [handledKey copy];

    double now = [NSDate timeIntervalSinceReferenceDate];
    sNextScores = now + kNoticeFirstCheck;
    sNextSchedule = now + kNoticeFirstCheck;
    ESPNPruneSeenNotices();
    // One line at launch, so a device run says what the alerts were set to.
    ESPNNoticeLog(@"start", [NSString stringWithFormat:
        @"favourites %ld, start %d, final %d, every %.0f s",
        (long)ESPNFavouriteCount(), ESPNStartAlertsEnabled(),
        ESPNFinalAlertsEnabled(), ESPNCheckInterval()], 0);

    [NSTimer scheduledTimerWithTimeInterval:kNoticeTick
                                     target:self
                                   selector:@selector(tick:)
                                   userInfo:nil
                                    repeats:YES];
}

+ (void)tick:(NSTimer *)timer {
    if (!ESPNAnyAlertsEnabled() || ESPNFavouriteCount() == 0) {
        // Said once, not every five seconds: an app with nothing to watch is
        // the normal case, and the log is read over ssh.
        static BOOL said = NO;
        if (!said) {
            said = YES;
            ESPNNoticeLog(@"idle", @"no favourite team, or both switches off", 0);
        }
        // A switch may have been turned off with starts still queued.
        if (!ESPNStartAlertsEnabled()) ESPNWithdrawAllStarts();
        return;
    }

    double now = [NSDate timeIntervalSinceReferenceDate];
    BOOL wantScores = (ESPNFinalAlertsEnabled() && now >= sNextScores);
    BOOL wantSchedule = (ESPNStartAlertsEnabled() && now >= sNextSchedule);
    if (!wantScores && !wantSchedule) return;
    if (sBusy) return;
    sBusy = YES;
    if (wantScores) sNextScores = now + ESPNCheckInterval();
    if (wantSchedule) sNextSchedule = now + kNoticeScheduleEvery;

    // One team id per league, from the store: what has to be fetched at all.
    NSMutableDictionary *byLeague = [NSMutableDictionary dictionary];
    NSDictionary *favourites = ESPNFavourites();
    for (NSString *slot in favourites) {
        NSDictionary *entry = [favourites objectForKey:slot];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        NSString *slug = [entry objectForKey:@"league"];
        NSString *teamId = [entry objectForKey:@"id"];
        if (![slug length] || ![teamId length]) continue;
        NSMutableSet *ids = [byLeague objectForKey:slug];
        if (!ids) { ids = [NSMutableSet set]; [byLeague setObject:ids forKey:slug]; }
        [ids addObject:teamId];
    }

    // Off the main thread: the app is drawing its board while this runs, and
    // the requests take a second or two each.
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableArray *games = [NSMutableArray array];
        NSMutableArray *nextGames = [NSMutableArray array];
        NSUInteger missed = 0;

        if (wantScores) {
            for (NSString *slug in byLeague) {
                NSData *json = ESPNFetch(ESPNScoreboardAPIURL(slug), 20.0);
                if (![json length]) continue;
                [games addObjectsFromArray:
                    ESPNFavouriteGamesInScoreboard(json, slug, [byLeague objectForKey:slug])];
            }
        }
        if (wantSchedule) {
            for (NSString *slug in byLeague) {
                for (NSString *teamId in [byLeague objectForKey:slug]) {
                    NSData *json = ESPNFetch(ESPNTeamAPIURL(slug, teamId), 20.0);
                    if (![json length]) { missed++; continue; }
                    NSDictionary *game = ESPNNextGameInTeamPayload(json, slug);
                    if (game) [nextGames addObject:game];
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            sBusy = NO;
            [self deliverGames:games nextGames:nextGames missed:missed];
        });
    });
}

+ (void)deliverGames:(NSArray *)games nextGames:(NSArray *)nextGames
               missed:(NSUInteger)missed {
    // Finals first: they are posted now, and only once, whatever the switch.
    NSArray *finals = ESPNPlanFinals(games, ESPNSeenNotices());
    for (NSDictionary *action in finals) {
        NSString *event = [action objectForKey:@"event"];
        ESPNPost([action objectForKey:@"text"], @"final", event, nil);
        ESPNMarkNoticeSeen(@"final", event);
    }

    if (!ESPNStartAlertsEnabled()) {
        // Queued starts do not outlive the switch that asked for them.
        for (NSString *event in ESPNScheduledStarts()) {
            ESPNWithdrawStart(event);
            ESPNUnscheduleStart(event);
        }
        return;
    }

    double now = [NSDate timeIntervalSinceReferenceDate];
    NSDictionary *plan = ESPNPlanSchedules(nextGames, ESPNScheduledStarts(), now);
    // A pass whose requests failed is not a team without a fixture: the first
    // checks after a cold launch are the ones that time out, and one failed
    // pass would delay a game start by another ten minutes.
    if (missed && ![nextGames count]) sNextSchedule = now + 120.0;
    for (NSString *event in [plan objectForKey:@"cancel"]) {
        ESPNWithdrawStart(event);
        ESPNUnscheduleStart(event);
    }
    for (NSDictionary *action in [plan objectForKey:@"schedule"]) {
        NSString *event = [action objectForKey:@"event"];
        ESPNPost([action objectForKey:@"text"], @"start", event, [action objectForKey:@"fire"]);
        ESPNScheduleStart(event, [action objectForKey:@"start"]);
    }
}

@end
