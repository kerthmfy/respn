// The pages both dylibs draw, in one place: RE-SPN answers the iPhone app's
// STATS, RECAP, story and video screens with them, and RE-SPNPad answers the
// iPad app's standings web view with the same page.
//
// Nothing here is a page the app still serves itself. Each one is built from the
// JSON the site API answers with, and each is deliberately plain: one stylesheet
// in the head, tables, no ES6 and no flexbox -- the UIWebView on 6.1.3 has
// neither. Only the video page carries a script, and it is three lines for the
// clip's full-screen player.

#import <Foundation/Foundation.h>
#include <TargetConditionals.h>

#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>

// A 6.1.3 web view plays a <video> inside the page itself when it allows
// inline media, and the app's own views do: the clip started inside its page,
// under a button the page drew. The clip belongs in the device's full-screen
// player, so every web view is told not to allow it. That answer is read when
// the clip starts, which is why the sweep is repeated: a view built after the
// page was handed over still gets it.
static void ESPNFullScreenClips(void) {
    NSMutableArray *stack = [NSMutableArray array];
    for (UIWindow *window in [[UIApplication sharedApplication] windows])
        [stack addObject:window];
    while ([stack count]) {
        UIView *view = [stack lastObject];
        [stack removeLastObject];
        if ([view isKindOfClass:[UIWebView class]])
            [(UIWebView *)view setAllowsInlineMediaPlayback:NO];
        [stack addObjectsFromArray:[view subviews]];
    }
}

// The clip's page is handed over just before its web view starts the clip, so
// the first sweep is at once and the later ones cover a view built after it.
static void ESPNFullScreenClipsSoon(void) {
    for (int i = 0; i < 3; i++)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ ESPNFullScreenClips(); });
}
#endif

// The box score page: the app's STATS tab, the standings tab and the video page
// are all this page with a different body. Kept in one place so they share the
// same dark stylesheet.
//
// A page with a width of 0 lays itself out at the device's width (the iPhone's
// screen, which is the web view's width there). The iPad's panels are narrower
// than its screen, so its page is given the panel's width instead: `width=240`
// tells a 6.1.3 UIWebView to lay the page out at 240 pt and keep it at scale 1.
static NSString *ESPNBoxScorePageWidth(NSString *title, NSString *body, double width) {
    NSString *viewport = (width > 0)
        ? [NSString stringWithFormat:@"<meta name=\"viewport\" content=\"width=%.0f,initial-scale=1\">",
                                    width]
        : @"<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">";
    return [NSString stringWithFormat:
        @"<!DOCTYPE html><html><head>%@"
         "<title>%@</title><style>"
         "body{margin:0;background:#0e0e0e;color:#f2f2f2;font:12px Helvetica,Arial,sans-serif;"
         "-webkit-text-size-adjust:none}"
         ".bar{background:#a11111;background:-webkit-gradient(linear,left top,left bottom,"
         "from(#c81717),to(#8c0d0d));border-bottom:1px solid #000;padding:7px 8px;"
         "font-weight:bold;font-style:italic;letter-spacing:.5px;text-shadow:0 -1px 0 #5a0000}"
         ".score{display:table;width:100%%;padding:8px}"
         ".score .t{display:table-row}"
         ".score .t span{display:table-cell;padding:2px 0;font-size:15px}"
         ".score .t .s{text-align:right;font-weight:bold}"
         ".status{color:#9a9a9a;font-size:11px;padding:0 8px 8px}"
         ".h{color:#bdbdbd;font-size:11px;font-weight:bold;letter-spacing:1px;"
         "padding:10px 8px 4px;border-top:1px solid #2a2a2a}"
         "table{width:100%%;table-layout:fixed;border-collapse:collapse;font-size:9px}"
         "th{color:#8d8d8d;font-weight:normal;text-align:right;padding:3px 1px;"
         "white-space:nowrap;border-bottom:1px solid #333}"
         "th.n,td.n{text-align:left}"
         "td{text-align:right;padding:3px 1px;white-space:nowrap;"
         "border-bottom:1px solid #1c1c1c;overflow:hidden}"
         "tr:nth-child(even) td{background:#161616}"
         ".none{padding:14px 8px;color:#aaa}"
         ".story{max-width:640px;margin:0 auto;padding:0 8px 12px;font-size:12px;"
         "line-height:1.45;color:#ddd}"
         ".story h2{font-size:15px;line-height:1.3;color:#fff;margin:4px 0 6px}"
         ".story p{margin:0 0 9px}"
         ".story .by{color:#8d8d8d;font-size:10px;margin-bottom:10px}"
         ".story a{color:#79b8ff;text-decoration:none}"
         ".player{position:relative;max-width:640px;margin:0 auto}"
         ".player video{display:block;width:100%%;background:#000}"
         // The iPad's story page is a full-screen web view, where 12 px across
         // 768 pt is unreadable: a wide page gets the reader's type and measure.
         "@media (min-width:480px){.story{font-size:16px;line-height:1.55}"
         ".story h2{font-size:24px}.story .by{font-size:12px}}"
         "</style></head><body>%@</body></html>", viewport, title, body];
}

static NSString *ESPNBoxScorePage(NSString *title, NSString *body) {
    return ESPNBoxScorePageWidth(title, body, 0);
}

static NSString *ESPNHTMLEscape(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || [s length] == 0) return @"";
    NSMutableString *out = [NSMutableString stringWithString:s];
    NSRange all;
    all = NSMakeRange(0, [out length]);
    [out replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:all];
    all = NSMakeRange(0, [out length]);
    [out replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:all];
    all = NSMakeRange(0, [out length]);
    [out replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:all];
    all = NSMakeRange(0, [out length]);
    [out replaceOccurrencesOfString:@"\"" withString:@"&quot;" options:0 range:all];
    return out;
}

static NSString *ESPNStringValue(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    id v = [(NSDictionary *)dict objectForKey:key];
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return nil;
}

static NSArray *ESPNArrayValue(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    id v = [(NSDictionary *)dict objectForKey:key];
    return [v isKindOfClass:[NSArray class]] ? v : nil;
}

static NSDictionary *ESPNDictValue(id dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    id v = [(NSDictionary *)dict objectForKey:key];
    return [v isKindOfClass:[NSDictionary class]] ? v : nil;
}

// One stat by its name: the site API sends `stats[]` as name/displayValue pairs,
// so the column is found by name and nothing about a sport is assumed.
static NSString *ESPNStatValue(NSArray *stats, NSString *name) {
    for (NSDictionary *stat in stats) {
        if (![stat isKindOfClass:[NSDictionary class]]) continue;
        if ([ESPNStringValue(stat, @"name") caseInsensitiveCompare:name] == NSOrderedSame)
            return ESPNStringValue(stat, @"displayValue");
    }
    return nil;
}

// A team entry's seed, from the `playoffSeed` stat. A payload without one sorts
// last, so nothing is lost.
static NSInteger ESPNSeedOf(id entry) {
    NSString *seed = ESPNStatValue(ESPNArrayValue(entry, @"stats"), @"playoffSeed");
    return [seed length] ? [seed integerValue] : NSIntegerMax;
}

static NSInteger ESPNSeedOrder(id a, id b, void *context) {
    (void)context;
    NSInteger first = ESPNSeedOf(a), second = ESPNSeedOf(b);
    if (first < second) return NSOrderedAscending;
    if (first > second) return NSOrderedDescending;
    return NSOrderedSame;
}

// The board's headline cell prints `lastModified` as it arrives, and the app's
// own payload carried "Wednesday, July 15, 2015"; the site API sends an ISO
// date ("2026-12-06T07:04:36Z"), which would print as is. It is put in the
// words the app's own payload used.
static NSString *ESPNHeadlineDate(NSString *published) {
    if ([published length] == 0) return nil;
    static NSDateFormatter *iso = nil;
    static NSDateFormatter *words = nil;
    if (!iso) {
        NSLocale *posix = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        iso = [[NSDateFormatter alloc] init];
        [iso setLocale:posix];
        [iso setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss'Z'"];
        [iso setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
        words = [[NSDateFormatter alloc] init];
        [words setLocale:[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"]];
        [words setDateFormat:@"EEEE, MMMM d, yyyy"];
    }
    NSDate *date = [iso dateFromString:published];
    if (!date) {
        [iso setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"];
        date = [iso dateFromString:published];
        [iso setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss'Z'"];
    }
    return date ? [words stringFromDate:date] : published;
}

// One headline item, in the shape both apps read: the iPhone's Headlines tab and
// the iPad's board both list a story as `linkText`, `description`, `itemDate` and
// a `storyId` link. Built from the site API's `articles[]`, whose headline,
// description and published date are the live ones.
static NSArray *ESPNHeadlineItems(NSData *news, NSString *league) {
    id root = nil;
    if ([news length]) root = [NSJSONSerialization JSONObjectWithData:news options:0 error:NULL];
    NSArray *articles = ESPNArrayValue(root, @"articles");
    if (![articles isKindOfClass:[NSArray class]]) articles = [NSArray array];

    NSMutableArray *items = [NSMutableArray arrayWithCapacity:[articles count]];
    for (NSDictionary *a in articles) {
        if (![a isKindOfClass:[NSDictionary class]]) continue;
        NSString *sid = ESPNStringValue(a, @"id");
        NSString *text = ESPNStringValue(a, @"headline");
        if ([text length] == 0) text = ESPNStringValue(a, @"linkText");
        if ([text length] == 0) continue;
        NSString *desc = ESPNStringValue(a, @"description");
        NSString *when = ESPNStringValue(a, @"published");
        if ([when length] == 0) when = ESPNStringValue(a, @"lastModified");
        NSString *share = @"";
        NSDictionary *web = ESPNDictValue(ESPNDictValue(a, @"links"), @"web");
        if (web) share = ESPNStringValue(web, @"href") ?: @"";

        NSMutableDictionary *item = [NSMutableDictionary dictionary];
        [item setObject:(sid ?: @"") forKey:@"id"];
        [item setObject:text forKey:@"linkText"];
        [item setObject:text forKey:@"headline"];
        [item setObject:(desc ?: @"") forKey:@"description"];
        [item setObject:(when ?: @"") forKey:@"itemDate"];
        [item setObject:(ESPNHeadlineDate(when) ?: when ?: @"") forKey:@"lastModified"];
        [item setObject:share forKey:@"shareURL"];
        if ([league length])
            [item setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                             league, @"league", league, @"sport", nil] forKey:@"omniture"];
        [item setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                         @"internal", @"type",
                         @"story", @"format",
                         @"", @"defaultFormat",
                         [NSString stringWithFormat:@"storyId=%@&appsrc=sc", sid ?: @""], @"uri",
                         @"", @"deleteUri", nil] forKey:@"link"];
        [items addObject:item];
    }
    return items;
}

// The board's video posters are on media.video-cdn.espn.com, which stopped
// answering (measured 2026-12-06: 504 after 42 s from the desktop, -1001 after
// 6.5 s on the device), while the same file answers on the clip API's CDN as
// espnmedia-cdn.akamaized.net/espn/media/common/<rest> (200, 164 771 B in
// 0.1 s). Plain http, as everywhere else here.
static NSString *ESPNLiveVideoImage(NSString *uri) {
    NSString *dead = @"https://media.video-cdn.espn.com/images/";
    if ([uri length] == 0 || ![uri hasPrefix:dead]) return uri;
    return [@"http://espnmedia-cdn.akamaized.net/espn/media/common/"
            stringByAppendingString:[uri substringFromIndex:[dead length]]];
}

// A clip's length arrives as seconds from the site API and as "(0:24)" from the
// app's own feed, which is the shape the board's section parses.
static NSString *ESPNClipDurationText(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if (![value isKindOfClass:[NSNumber class]]) return nil;
    NSInteger seconds = [value integerValue];
    if (seconds <= 0) return nil;
    return [NSString stringWithFormat:@"(%ld:%02ld)", (long)(seconds / 60),
            (long)(seconds % 60)];
}

// The live clips, in the shape the app's own Videos section draws, for the
// section's items and for the board's: `headline`, `description`, the poster on
// the CDN copy, `link.uri` with the clip's id, `shareURL` and the page the app
// opens. The app's own list was measured stale on 2026-12-07: its newest NBA
// clip was `2026-12-06T01:58:10Z`, where the clips API had
// `2026-12-06T22:15:52Z`.
static NSArray *ESPNVideoSectionItems(NSData *clips, NSString *league) {
    id root = nil;
    if ([clips length]) root = [NSJSONSerialization JSONObjectWithData:clips options:0 error:NULL];
    NSArray *videos = ESPNArrayValue(root, @"videos");
    if (![videos isKindOfClass:[NSArray class]]) videos = [NSArray array];

    NSMutableArray *items = [NSMutableArray arrayWithCapacity:[videos count]];
    for (NSDictionary *v in videos) {
        if (![v isKindOfClass:[NSDictionary class]]) continue;
        id value = [v objectForKey:@"id"];
        NSString *sid = [value isKindOfClass:[NSNumber class]] ? [value stringValue] : value;
        NSString *headline = ESPNStringValue(v, @"headline");
        if (![sid isKindOfClass:[NSString class]] || [sid length] == 0) continue;
        if ([headline length] == 0) continue;
        NSString *desc = ESPNStringValue(v, @"description");
        NSString *when = ESPNStringValue(v, @"lastModified");
        NSString *poster = ESPNStringValue(
            ESPNDictValue(ESPNDictValue(v, @"posterImages"), @"default"), @"href");
        if ([poster length] == 0) poster = ESPNStringValue(v, @"thumbnail");
        if ([[poster lowercaseString] hasPrefix:@"https://"])
            poster = [@"http://" stringByAppendingString:[poster substringFromIndex:8]];

        NSMutableDictionary *item = [NSMutableDictionary dictionary];
        [item setObject:sid forKey:@"id"];
        [item setObject:headline forKey:@"headline"];
        [item setObject:(desc ?: headline) forKey:@"description"];
        [item setObject:(when ?: @"") forKey:@"itemDate"];
        NSString *duration = ESPNClipDurationText([v objectForKey:@"duration"]);
        if ([duration length]) [item setObject:duration forKey:@"duration"];
        if ([poster length])
            [item setObject:[NSDictionary dictionaryWithObject:poster forKey:@"uri"]
                     forKey:@"image"];
        if ([league length])
            [item setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                             league, @"league", league, @"sport", nil] forKey:@"omniture"];
        [item setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                         @"internal", @"type",
                         @"video", @"format",
                         @"", @"defaultFormat",
                         [NSString stringWithFormat:@"vid=%@&appsrc=sc", sid], @"uri",
                         @"", @"deleteUri", nil] forKey:@"link"];
        [item setObject:[NSString stringWithFormat:@"http://www.espn.com/video/clip?id=%@", sid]
                 forKey:@"shareURL"];
        [item setObject:[NSString stringWithFormat:@"http://m.espn.com/general/video.mp4?id=%@", sid]
                 forKey:@"location"];
        [items addObject:item];
    }
    return items;
}

// The drawer's Favorite Sports section is the app's own personalization, and it
// is dead: its rows are personalization links, which the app only answers with
// the account it was signed in to, so signed out the section is a bar with
// nothing under it (measured 2026-12-07: `settings.mysports` carries only its
// Add Sport editor, and the account it asks for cannot be signed in to any
// more). The section is removed from the drawer rather than left empty, and
// every section the menu carries that is that one goes: it is the section
// named `mysports`, or headed "Favorite Sports" when the app drew its own.
static NSData *ESPNDrawerWithoutFavouriteSports(NSData *main) {
    if (![main length]) return main;
    id root = [NSJSONSerialization JSONObjectWithData:main
                                            options:NSJSONReadingMutableContainers
                                              error:NULL];
    NSDictionary *menu = ESPNDictValue(root, @"menu");
    NSArray *sections = ESPNArrayValue(menu, @"contents");
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:[sections count]];
    BOOL removed = NO;
    for (NSDictionary *section in sections) {
        BOOL favourite = NO;
        if ([section isKindOfClass:[NSDictionary class]]) {
            // A section with no `name` is not the one: a message to nil
            // answers NSOrderedSame, which made the first section the
            // favourite one (measured on the Mac, 2026-12-07: its MLB row was
            // the one read as the favourite section).
            NSString *name = ESPNStringValue(section, @"name");
            NSString *header = ESPNStringValue(section, @"header");
            favourite = ([name length] && [name caseInsensitiveCompare:@"mysports"] == NSOrderedSame) ||
                        ([header length] && [header caseInsensitiveCompare:@"Favorite Sports"] == NSOrderedSame);
        }
        if (!favourite) {
            [kept addObject:section];
            continue;
        }
        removed = YES;
    }
    if (!removed) return main;
    [(NSMutableDictionary *)menu setObject:kept forKey:@"contents"];
    return [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
}

// The app's own row for a sport, inside its "More Sports" group. That group's
// rows are the sport groups (Football, Baseball, Basketball, …) and a sport's
// row sits in one of them, or in a group inside one, so the groups are walked:
// a group's `children` are its own groups, and each one's `contents` its rows.
// The groups have no link, so the row is found by its own name.
static NSDictionary *ESPNDrawerSportIn(NSDictionary *node, NSString *name) {
    for (NSDictionary *row in ESPNArrayValue(node, @"contents")) {
        if (![row isKindOfClass:[NSDictionary class]]) continue;
        NSString *shown = ESPNStringValue(row, @"name");
        // A row with no name is not the sport's: a message to nil answers
        // NSOrderedSame, which made the first row of a group the one.
        if ([shown length] &&
            [ESPNStringValue(ESPNDictValue(row, @"link"), @"uri") length] &&
            [shown caseInsensitiveCompare:name] == NSOrderedSame) return row;
        for (NSDictionary *group in ESPNArrayValue(row, @"children")) {
            if (![group isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *found = ESPNDrawerSportIn(group, name);
            if (found) return found;
        }
    }
    // A group the row itself is: the "More Sports" row and each sport group
    // keep their rows in their `children`, the groups inside them in `contents`.
    for (NSDictionary *group in ESPNArrayValue(node, @"children")) {
        if (![group isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *found = ESPNDrawerSportIn(group, name);
        if (found) return found;
    }
    return nil;
}

// A PickCenter button carries no `format` at all, only a share URL that leaves
// the app, so a missing format is a miss too -- it is not an unknown shape.
// Only an element that is not a dictionary with a `link` is kept: an empty bar
// is worse than a dead button.
static BOOL ESPNButtonIsRevivable(id button) {
    if (![button isKindOfClass:[NSDictionary class]]) return YES;
    id link = [(NSDictionary *)button objectForKey:@"link"];
    if (![link isKindOfClass:[NSDictionary class]]) return YES;
    id format = [(NSDictionary *)link objectForKey:@"format"];
    if (![format isKindOfClass:[NSString class]]) return NO;
    return ([(NSString *)format caseInsensitiveCompare:@"gamecast"] == NSOrderedSame);
}

static NSArray *ESPNRevivableButtons(NSArray *buttons) {
    if (![buttons isKindOfClass:[NSArray class]]) return buttons;
    NSUInteger total = [buttons count];
    if (total == 0) return buttons;
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:total];
    for (id button in buttons) {
        if (ESPNButtonIsRevivable(button)) [kept addObject:button];
    }
    return ([kept count] == total) ? buttons : kept;
}

// A date tapped is a day where the phone is, and ESPN's `date` is a US day: its
// games carry `gameDate` at 00:00Z of the next UTC day, so east of UTC they
// fall on the day after the date asked (measured on the iPhone on 2026-12-22:
// tapping the label DEC 23 asked date=20261223 and its games carry gameDate
// 2026-12-24T00:00Z, 08:00 on Dec 24 in PHT). The date asked is moved back a
// day before it is dialled (ESPNDateBackURL), and the games come back as the
// ones played on the day the label names, at the hour they are played there.

// The board's `subNav.current` is the day the app lights, and the app lights a
// day behind it: measured on the iPhone on 2026-12-22, a board whose subNav
// read 2026-12-22T08:00:00Z lit DEC 21, and one reading 2026-12-23T08:00:00Z
// lit DEC 22. The board dialled is the day before the label tapped, so two days
// on, the day lit is the label tapped:
//
//   board of date=20261222 (subNav 2026-12-22T08:00:00Z) -> 2026-12-24T08:00:00Z
//   board with no date asked (ESPN's US today)           -> that day + two
//
// so the strip's labels are the phone's days, and its default lights today.
static NSData *ESPNDashboardWithLocalDay(NSData *dashboard, NSInteger timeOffset,
                                         NSInteger days) {
    if (![dashboard length] || timeOffset <= 0 || days <= 0) return dashboard;
    id root = [NSJSONSerialization JSONObjectWithData:dashboard
                                            options:NSJSONReadingMutableContainers
                                              error:NULL];
    NSDictionary *board = ESPNDictValue(root, @"dashboard");
    NSMutableDictionary *subNav = (NSMutableDictionary *)ESPNDictValue(board, @"subNav");
    if (![subNav isKindOfClass:[NSMutableDictionary class]]) return dashboard;
    NSString *current = ESPNStringValue(subNav, @"current");
    if (![current length]) return dashboard;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss'Z'"];
    [formatter setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
    NSDate *day = [formatter dateFromString:current];
    if (!day) return dashboard;
    NSString *text = [formatter stringFromDate:
        [day dateByAddingTimeInterval:(double)days * 86400.0]];
    if (![text length]) return dashboard;
    [subNav setObject:text forKey:@"current"];
    NSData *out = [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
    return [out length] ? out : dashboard;
}

// The iPad's dated board carries `subNav.current` at 17:00Z -- 01:00 the next
// day in PHT -- and the app lights that local day. Soccer's games are that
// date's own evening (a kick-off at 15:00Z is 23:00 in PHT the same day), so
// the light should be the date asked: `subNav.current` is moved back nine
// hours, 08:00Z of the same day, 16:00 in PHT.
static NSData *ESPNDashboardWithSoccerDay(NSData *dashboard) {
    if (![dashboard length]) return dashboard;
    id root = [NSJSONSerialization JSONObjectWithData:dashboard
                                            options:NSJSONReadingMutableContainers
                                              error:NULL];
    NSDictionary *board = ESPNDictValue(root, @"dashboard");
    NSMutableDictionary *subNav = (NSMutableDictionary *)ESPNDictValue(board, @"subNav");
    if (![subNav isKindOfClass:[NSMutableDictionary class]]) return dashboard;
    NSString *current = ESPNStringValue(subNav, @"current");
    if (![current length]) return dashboard;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss'Z'"];
    [formatter setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
    NSDate *day = [formatter dateFromString:current];
    if (!day) return dashboard;
    NSString *text = [formatter stringFromDate:
        [day dateByAddingTimeInterval:-9 * 3600.0]];
    if (![text length]) return dashboard;
    [subNav setObject:text forKey:@"current"];
    NSData *out = [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
    return [out length] ? out : dashboard;
}

// The iPad's board is its payload's sections side by side (SCORES, VIDEOS,
// HEADLINES, STANDINGS), and the STANDINGS panel is a `webview` section whose
// `url` is the board's own standings route. The app's own payload carries it
// for most boards and leaves it out for others (measured 2026-12-07: F1, NCAAM,
// NBA, the Premier League and MLB carry it, NCAAF does not), so a board without
// one gets it: every board then has a standings panel, and its url is the
// board's own, which the tweak answers with that sport's own category.
static NSData *ESPNDashboardWithStandings(NSData *dashboard, NSString *board) {
    if (![dashboard length] || ![board length]) return dashboard;
    id root = [NSJSONSerialization JSONObjectWithData:dashboard
                                            options:NSJSONReadingMutableContainers
                                              error:NULL];
    NSDictionary *carrier = ESPNDictValue(root, @"dashboard");
    NSArray *sections = ESPNArrayValue(carrier, @"sections");
    if (![sections isKindOfClass:[NSArray class]]) return dashboard;
    for (NSDictionary *section in sections) {
        if (![section isKindOfClass:[NSDictionary class]]) continue;
        NSString *type = ESPNStringValue(section, @"type");
        if ([type caseInsensitiveCompare:@"webview"] == NSOrderedSame) return dashboard;
    }
    NSMutableArray *drawn = [NSMutableArray arrayWithArray:sections];
    [drawn addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                       @"Standings", @"header",
                       @"webview", @"type",
                       [NSString stringWithFormat:
                        @"http://scores.espn.com/allsports/scorecenter/standings/build?%@",
                        board], @"url",
                       nil]];
    [(NSMutableDictionary *)carrier setObject:drawn forKey:@"sections"];
    return [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
}

// The drawer's Sports section is the app's own list, and it lists only what the
// app's own top level carries: MLB, NFL, NBA, NHL, PGA Tour and NASCAR, where
// the WNBA, the college boards, MLS, the Premier League, LaLiga and Formula 1
// are kept one tap deeper, inside its own "More Sports" group (measured on the
// iPad, 2026-12-07). A row there is the app's own, and everything a tap and a
// cell read is on it: `link.format` is `dashboard`, and it carries the link's
// `linkId`, the row's `uid` and `context: sport`. The rows added earlier were
// `format: item` rows the app had built from nothing, and they neither opened
// nor drew as a sport does (reported on the iPad, 2026-12-07).
//
// So the row is lifted into the section as it stands, and only its name is the
// section's: the app calls the Premier League's row "English PL" for its
// submenu. Nothing is invented: a sport the app's own tree does not carry is
// left out, and the rows go before the "More Sports" group row, which opens
// the Add Sport editor and belongs at the end.
//
// `sports` is {title, hoist} per sport (ESPNMenuLeagueRows): the name the
// section shows, and the name of the app's own row inside "More Sports". A
// sport the section already carries (by its link) is left alone.
static NSData *ESPNDrawerWithSports(NSData *main, NSArray *sports) {
    if (![main length] || ![sports count]) return main;
    id root = [NSJSONSerialization JSONObjectWithData:main
                                            options:NSJSONReadingMutableContainers
                                              error:NULL];
    NSDictionary *menu = ESPNDictValue(root, @"menu");
    NSArray *sections = ESPNArrayValue(menu, @"contents");
    NSDictionary *section = nil;
    NSMutableArray *rows = nil;
    for (NSDictionary *entry in sections) {
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        NSString *header = ESPNStringValue(entry, @"header");
        // A section with no header is not the sports list: a message to nil
        // answers NSOrderedSame, which made the first section the sports one.
        if (![header length] ||
            [header caseInsensitiveCompare:@"Sports"] != NSOrderedSame) continue;
        section = entry;
        rows = [NSMutableArray arrayWithArray:ESPNArrayValue(entry, @"contents")];
        break;
    }
    if (!section || !rows) return main;

    // The rows 1.11.1 added are `format: item` rows of the tweak's own, and
    // the app's own list carries no such row: its Home row is `dashboardTop`
    // and its sports rows are `dashboard` (measured on the iPad, 2026-12-07).
    // A device that ran 1.11.1 still carries them in its cached menu, so they
    // are dropped here, and the app's own rows take their place.
    BOOL changed = NO;
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:[rows count]];
    for (NSDictionary *row in rows) {
        if (![row isKindOfClass:[NSDictionary class]]) {
            [kept addObject:row];
            continue;
        }
        // A row with no `format` is not one of them: a message to nil answers
        // NSOrderedSame, which dropped every row of the section (measured on
        // the Mac, 2026-12-07: its Sports section came back empty).
        NSString *format = ESPNStringValue(ESPNDictValue(row, @"link"), @"format");
        if ([format length] && [format caseInsensitiveCompare:@"item"] == NSOrderedSame) {
            changed = YES;
            continue;
        }
        [kept addObject:row];
    }
    rows = kept;

    // The app's own last row is its "More Sports" group, which holds every
    // sport its section does not list.
    NSDictionary *more = nil;
    NSInteger last = (NSInteger)[rows count];
    for (NSInteger i = 0; i < (NSInteger)[rows count]; i++) {
        NSDictionary *row = [rows objectAtIndex:i];
        if (![row isKindOfClass:[NSDictionary class]]) continue;
        if ([ESPNStringValue(row, @"type") caseInsensitiveCompare:@"group"] == NSOrderedSame) {
            more = row;
            last = i;
            break;
        }
    }
    if (!more) {
        if (!changed) return main;
        [(NSMutableDictionary *)section setObject:rows forKey:@"contents"];
        return [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
    }

    for (NSDictionary *sport in sports) {
        if (![sport isKindOfClass:[NSDictionary class]]) continue;
        NSString *title = ESPNStringValue(sport, @"title");
        NSString *hoist = ESPNStringValue(sport, @"hoist");
        if (![title length] || ![hoist length]) continue;
        NSDictionary *row = ESPNDrawerSportIn(more, hoist);
        NSString *uri = ESPNStringValue(ESPNDictValue(row, @"link"), @"uri");
        if (![uri length]) continue;
        BOOL listed = NO;
        for (NSDictionary *entry in rows) {
            if (![entry isKindOfClass:[NSDictionary class]]) continue;
            NSString *taken = ESPNStringValue(ESPNDictValue(entry, @"link"), @"uri");
            if (![taken isEqualToString:uri]) continue;
            listed = YES;
            break;
        }
        if (listed) continue;
        NSMutableDictionary *carried = [NSMutableDictionary dictionaryWithDictionary:row];
        [carried setObject:title forKey:@"name"];
        [rows insertObject:carried atIndex:(NSUInteger)last];
        last++;
        changed = YES;
    }
    if (!changed) return main;
    [(NSMutableDictionary *)section setObject:rows forKey:@"contents"];
    return [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
}

// The drawer is not asked for on every launch: the app keeps the menu it last
// read in its own preferences, under `espnsc.bootstrap.menu` (measured on the
// iPad, 2026-12-07: the app made no request for `main` at all, and its cache
// carried the seven sports rows), so a rewrite of the payload never reached
// the drawer. The cached copy is rewritten in place, with the same two
// builders a fresh payload gets, before the app draws it: the dead Favorite
// Sports bar is removed, and the sports the app never listed are added.
static NSInteger ESPNDrawerInPreferences(NSArray *leagues) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id menu = [defaults objectForKey:@"espnsc.bootstrap.menu"];
    if (![menu isKindOfClass:[NSDictionary class]]) return 0;
    // The cached value is the menu itself, where a payload carries it under
    // `menu`, so it is wrapped for the two builders and unwrapped after them.
    NSDictionary *wrapped = [NSDictionary dictionaryWithObject:menu forKey:@"menu"];
    NSData *plain = [NSJSONSerialization dataWithJSONObject:wrapped options:0 error:NULL];
    if (![plain length]) return 1;
    NSData *kept = ESPNDrawerWithoutFavouriteSports(plain);
    NSData *drawn = ESPNDrawerWithSports(kept, leagues);
    if (![drawn length] || [drawn isEqualToData:plain]) return 2;
    id root = [NSJSONSerialization JSONObjectWithData:drawn options:0 error:NULL];
    id out = ESPNDictValue(root, @"menu");
    if (![out isKindOfClass:[NSDictionary class]]) return 1;
    [defaults setObject:out forKey:@"espnsc.bootstrap.menu"];
    [defaults synchronize];
    return 3;
}

// The iPad's board carries its headlines and its videos in the dashboard
// payload, and both have frozen on the app's side of the wire: measured on
// 2026-12-06, every NBA headline is from July 2015 (`itemDate`
// `2015-07-15T22:07:43Z`) and every video poster is on a host that answers
// 504. The live news replaces the headlines section's items, the live clips
// replace the videos section's, and the app's Cold Hard Facts cell is dropped:
// its own page is a static 2015 fact, the same on every request.
//
// A section refresh hands over one section, not the board (`sections:1` is the
// videos, `sections:2` the headlines), and the app expects one back: a
// headlines section is not added there, and a section the payload does not
// carry is not invented. `clips` may be nil, and then the posters are pointed
// at the CDN copy instead.
static NSData *ESPNDashboardWithHeadlines(NSData *dashboard, NSData *news,
                                          NSData *clips, NSString *league,
                                          BOOL sectionOnly) {
    id root = nil;
    if ([dashboard length])
        root = [NSJSONSerialization JSONObjectWithData:dashboard
                                              options:NSJSONReadingMutableContainers
                                                error:NULL];
    NSDictionary *board = ESPNDictValue(root, @"dashboard");
    NSArray *sections = ESPNArrayValue(board, @"sections");
    if (![sections count]) return dashboard;

    // Every game's own `buttons` array is filtered here: tickets and PickCenter
    // leave the app, and a watch link is a video page that is just as dead
    // (see ESPNRevivableButtons). The iPad has no button-bar class to hook --
    // `ESPNSCMacroButtonsView` is not in ScoreCenterXL at all (checked on the
    // device on 2026-12-07), so the bar is rebuilt in the payload instead.
    BOOL changed = NO;
    for (NSDictionary *section in sections) {
        if (![section isKindOfClass:[NSDictionary class]]) continue;
        for (NSDictionary *body in ESPNArrayValue(section, @"contents")) {
            if (![body isKindOfClass:[NSDictionary class]]) continue;
            for (NSDictionary *event in ESPNArrayValue(body, @"contents")) {
                if (![event isKindOfClass:[NSDictionary class]]) continue;
                NSArray *buttons = ESPNArrayValue(event, @"buttons");
                if (![buttons count]) continue;
                NSArray *kept = ESPNRevivableButtons(buttons);
                if (kept == buttons) continue;
                [(NSMutableDictionary *)event setObject:kept forKey:@"buttons"];
                changed = YES;
            }
        }
    }

    NSArray *live = ESPNHeadlineItems(news, league);
    if ([live count]) {
        BOOL found = NO;
        for (NSDictionary *section in sections) {
            if (![section isKindOfClass:[NSDictionary class]]) continue;
            if ([ESPNStringValue(section, @"type") caseInsensitiveCompare:@"headlines"] != NSOrderedSame)
                continue;
            for (NSDictionary *sectionBody in ESPNArrayValue(section, @"contents")) {
                if (![sectionBody isKindOfClass:[NSDictionary class]]) continue;
                [(NSMutableDictionary *)sectionBody setObject:live forKey:@"contents"];
                changed = YES;
                found = YES;
            }
        }
        // Some boards have no Headlines section at all (measured 2026-12-06:
        // NCAAF, NCAAM, EPL and LaLiga), and the panel would stay empty. The
        // section is added in the app's own shape, after the others -- on a
        // board, never on a single section handed over for a refresh.
        if (!found && !sectionOnly) {
            NSDictionary *section = [NSDictionary dictionaryWithObjectsAndKeys:
                @"headlines", @"type",
                @"Headlines", @"header",
                [NSArray arrayWithObject:[NSDictionary dictionaryWithObjectsAndKeys:
                    @"itemDate", @"sort", live, @"contents", nil]], @"contents",
                nil];
            [(NSMutableArray *)sections addObject:section];
            changed = YES;
        }
    }

    // The videos' list is stale and its posters are on the dead host: the live
    // clips replace the items where they arrived, and the posters are pointed
    // at the CDN copy where they did not.
    NSArray *liveClips = ESPNVideoSectionItems(clips, league);
    for (NSDictionary *section in sections) {
        if (![section isKindOfClass:[NSDictionary class]]) continue;
        if ([ESPNStringValue(section, @"type") caseInsensitiveCompare:@"videos"] != NSOrderedSame)
            continue;
        for (NSDictionary *sectionBody in ESPNArrayValue(section, @"contents")) {
            if ([liveClips count]) {
                [(NSMutableDictionary *)sectionBody setObject:liveClips forKey:@"contents"];
                changed = YES;
                continue;
            }
            for (NSDictionary *item in ESPNArrayValue(sectionBody, @"contents")) {
                NSDictionary *image = ESPNDictValue(item, @"image");
                NSString *uri = ESPNStringValue(image, @"uri");
                NSString *poster = ESPNLiveVideoImage(uri);
                if (poster == uri) continue;
                [(NSMutableDictionary *)image setObject:poster forKey:@"uri"];
                changed = YES;
            }
        }
    }
    if (!changed) return dashboard;
    return [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
}

// The story's own links lead to espn.com, which the app's web view cannot use:
// a tap on one leaves the reader for a site that goes nowhere. The text is kept
// and the links are dropped, so the page is a reader.
static NSString *ESPNWithoutLinks(NSString *html) {
    if ([html length] == 0) return html;
    NSMutableString *out = [NSMutableString stringWithString:html];
    NSArray *patterns = [NSArray arrayWithObjects:@"<a\\b[^>]*>", @"</a>", nil];
    for (NSString *pattern in patterns) {
        NSRegularExpression *regex =
            [NSRegularExpression regularExpressionWithPattern:pattern
                                                     options:NSRegularExpressionCaseInsensitive
                                                       error:NULL];
        [regex replaceMatchesInString:out options:0
                               range:NSMakeRange(0, [out length]) withTemplate:@""];
    }
    return out;
}

// A story from the site API's news endpoint: the same `story` HTML as the recap,
// only the article is at the top level instead of under `article`. The iPhone's
// story page and the iPad's tapped story both draw it.
static NSString *ESPNStoryHTML(NSData *json) {
    id root = nil;
    if ([json length]) root = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
    NSArray *items = ESPNArrayValue(root, @"headlines");
    NSDictionary *article = [items count] ? [items objectAtIndex:0] : nil;
    NSString *headline = ESPNStringValue(article, @"headline");
    NSString *story = ESPNStringValue(article, @"story");
    if (![article isKindOfClass:[NSDictionary class]] || ([headline length] == 0 && [story length] == 0))
        return ESPNBoxScorePage(@"Story",
                                @"<div class=bar>STORY</div>"
                                 "<div class=none>This story is not available.</div>");

    NSMutableString *body = [NSMutableString string];
    [body appendString:@"<div class=bar>STORY</div><div class=story>"];
    if ([headline length]) [body appendFormat:@"<h2>%@</h2>", ESPNHTMLEscape(headline)];
    NSString *byline = ESPNStringValue(article, @"byline");
    NSString *published = ESPNStringValue(article, @"published");
    NSMutableArray *by = [NSMutableArray array];
    if ([byline length]) [by addObject:byline];
    if ([published length]) [by addObject:(ESPNHeadlineDate(published) ?: published)];
    if ([by count])
        [body appendFormat:@"<div class=by>%@</div>", ESPNHTMLEscape([by componentsJoinedByString:@" · "])];
    if ([story length]) [body appendString:ESPNWithoutLinks(story)];
    [body appendString:@"</div>"];
    return ESPNBoxScorePage(@"Story", body);
}

// A clip from the site API. iOS 6's <video> plays HLS, so the page points at the
// clip's HLS playlist and the device's own player takes it from there; a clip with
// no HLS falls back to its plain mp4, which the same player also takes.
static NSString *ESPNVideoHTML(NSData *json) {
    id root = nil;
    if ([json length]) root = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
    NSArray *items = ESPNArrayValue(root, @"videos");
    NSDictionary *clip = [items count] ? [items objectAtIndex:0] : nil;
    NSDictionary *source = ESPNDictValue(ESPNDictValue(clip, @"links"), @"source");
    NSString *hls = ESPNStringValue(ESPNDictValue(source, @"HLS"), @"href");
    if ([hls length] == 0) hls = ESPNStringValue(ESPNDictValue(source, @"HD"), @"href");
    if ([hls length] == 0) hls = ESPNStringValue(source, @"href");
    if (![clip isKindOfClass:[NSDictionary class]] || [hls length] == 0)
        return ESPNBoxScorePage(@"Video",
                                @"<div class=bar>VIDEO</div>"
                                 "<div class=none>This clip has no playable copy.</div>");

    NSString *headline = ESPNStringValue(clip, @"headline");
    NSString *description = ESPNStringValue(clip, @"description");
    // `posterImages.default` is an object of its own ({href,width,height}),
    // so the href is read from it, and the thumbnail is only a fallback.
    NSString *poster = ESPNStringValue(
        ESPNDictValue(ESPNDictValue(clip, @"posterImages"), @"default"), @"href");
    if ([poster length] == 0) poster = ESPNStringValue(clip, @"thumbnail");
    // Plain http, as everywhere else here: the 2011 stack's TLS is what this
    // device cannot be relied on for, and ESPN's CDN answers http as well.
    if ([[hls lowercaseString] hasPrefix:@"https://"])
        hls = [@"http://" stringByAppendingString:[hls substringFromIndex:8]];
    if ([[poster lowercaseString] hasPrefix:@"https://"])
        poster = [@"http://" stringByAppendingString:[poster substringFromIndex:8]];
    NSMutableString *body = [NSMutableString string];
    [body appendString:@"<div class=bar>VIDEO</div><div class=story>"];
    // One button, the video's own: the page used to draw a second one on top
    // of it, so the real control sat behind that drawn arrow and a tap on the
    // drawn one played the clip inside the page.
    [body appendFormat:@"<div class=player><video id=v controls=\"controls\" width=\"100%%\""
                       " poster=\"%@\" src=\"%@\"></video>",
                       ESPNHTMLEscape(poster ?: @""), ESPNHTMLEscape(hls)];
    // The page's own button played the clip inside the page, and the video's
    // real control was behind that arrow: the button is gone, and the play
    // event asks for full screen when the view has started the clip inline
    // anyway. A view that plays it in the device's own player is already there.
    [body appendString:@"<script>var v=document.getElementById('v');"
                   "if(v&&v.webkitEnterFullScreen)v.addEventListener('play',function(){"
                   "if(v.webkitDisplayingFullscreen===false)v.webkitEnterFullScreen();},false);"
                   "</script>"];
    [body appendString:@"</div>"];
    if ([headline length]) [body appendFormat:@"<h2>%@</h2>", ESPNHTMLEscape(headline)];
    if ([description length]) [body appendFormat:@"<p>%@</p>", ESPNHTMLEscape(description)];
    [body appendString:@"</div>"];
    return ESPNBoxScorePage(@"Video", body);
}

// The standings tab: one block per conference, one row per team. The payload is
// the site API's v2 standings -- children[] of conferences, each carrying its own
// standings.entries[] with the team and its stats.
//
// The payload's own order is not the table's. Measured on 2026-12-06: the NBA
// lists its last seed first (MIL 5-18, seeded 15, first) and its first seed last
// (PHI 18-6, seeded 1, last), where ESPN's page runs 1 to 15; the NFL and NHL
// run the other way. Every team table is therefore put in `playoffSeed` order,
// with the seed in a `#` column, the way ESPN's own page shows it.
//
// Racing is the same shape with an athlete where a team would be: `team` is absent
// and `athlete` carries the driver, with `rank` and `championshipPts` as the two
// stats it has (measured on 2026-12-06: 40 entries, Kyle Larson first with
// rank 1 and 2501 points). That table reads POS, DRIVER, PTS.
static NSString *ESPNStandingsHTMLWidth(NSData *json, double width) {
    id root = nil;
    if ([json length]) root = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
    NSArray *children = ESPNArrayValue(root, @"children");
    if ([children count] == 0)
        return ESPNBoxScorePageWidth(@"Standings",
                                     @"<div class=bar>STANDINGS</div>"
                                      "<div class=none>ESPN has no standings for this sport.</div>",
                                     width);

    // Which table this is: the first entry with any standings says it, a team one
    // carries `team` and a driver one carries `athlete`.
    BOOL drivers = NO;
    for (NSDictionary *child in children) {
        if (![child isKindOfClass:[NSDictionary class]]) continue;
        NSArray *entries = ESPNArrayValue(ESPNDictValue(child, @"standings"), @"entries");
        if ([entries count] == 0) continue;
        drivers = (ESPNDictValue([entries objectAtIndex:0], @"athlete") != nil);
        break;
    }

    NSMutableString *body = [NSMutableString string];
    if (drivers)
        // Three columns: the position, the driver, and the points.
        [body appendString:@"<style>th.p,td.p{text-align:left;width:14%}"
                      "th.n,td.n{width:60%}th:last-child,td:last-child{padding-right:8px}"
                      "</style>"];
    else
        // Six columns: the seed, the team, then W, L, PCT and GB. The seed is two
        // digits at most, and the last column keeps clear of the edge so GB is
        // never cut off.
        [body appendString:@"<style>th.p,td.p{text-align:left;width:8%}"
                      "th.n,td.n{width:28%}th:last-child,td:last-child{padding-right:8px}"
                      "</style>"];
    [body appendString:@"<div class=bar>STANDINGS</div>"];
    BOOL wroteTable = NO;
    for (NSDictionary *child in children) {
        if (![child isKindOfClass:[NSDictionary class]]) continue;
        NSArray *entries = ESPNArrayValue(ESPNDictValue(child, @"standings"), @"entries");
        if ([entries count] == 0) continue;

        wroteTable = YES;
        NSString *conference = ESPNStringValue(child, @"name");
        if ([conference length])
            [body appendFormat:@"<div class=h>%@</div>", ESPNHTMLEscape(conference)];
        if (drivers)
            [body appendString:@"<table><tr><th class=p>POS</th><th class=n>DRIVER</th>"
                              "<th>PTS</th></tr>"];
        else
            [body appendString:@"<table><tr><th class=p>#</th><th class=n>TEAM</th><th>W</th>"
                              "<th>L</th><th>PCT</th><th>GB</th></tr>"];
        // A payload with seeds is put in seed order; one without any (a league
        // table) keeps the order it arrived in, which is the table's own.
        if (!drivers && [entries count] &&
            ESPNSeedOf([entries objectAtIndex:0]) != NSIntegerMax)
            entries = [entries sortedArrayUsingFunction:ESPNSeedOrder context:NULL];
        NSUInteger row = 0;
        for (NSDictionary *entry in entries) {
            if (![entry isKindOfClass:[NSDictionary class]]) continue;
            row++;
            NSArray *stats = ESPNArrayValue(entry, @"stats");
            if (drivers) {
                NSDictionary *athlete = ESPNDictValue(entry, @"athlete");
                NSString *driver = ESPNStringValue(athlete, @"displayName");
                if ([driver length] == 0) driver = ESPNStringValue(athlete, @"shortName");
                if ([driver length] == 0) continue;
                NSString *position = ESPNStatValue(stats, @"rank");
                NSString *points = ESPNStatValue(stats, @"championshipPts");
                [body appendFormat:@"<tr><td class=p>%@</td><td class=n>%@</td><td>%@</td></tr>",
                                   ESPNHTMLEscape(position ?: @"-"), ESPNHTMLEscape(driver),
                                   ESPNHTMLEscape(points ?: @"-")];
                continue;
            }
            NSDictionary *team = ESPNDictValue(entry, @"team");
            NSString *abbr = ESPNStringValue(team, @"abbreviation");
            if ([abbr length] == 0) abbr = ESPNStringValue(team, @"shortDisplayName");
            if ([abbr length] == 0) continue;
            NSString *seed = ESPNStatValue(stats, @"playoffSeed");
            if ([seed length] == 0)
                seed = [NSString stringWithFormat:@"%lu", (unsigned long)row];
            NSString *wins = ESPNStatValue(stats, @"wins");
            NSString *losses = ESPNStatValue(stats, @"losses");
            NSString *pct = ESPNStatValue(stats, @"winPercent");
            NSString *behind = ESPNStatValue(stats, @"gamesBehind");
            if ([behind length] == 0) behind = @"-";
            [body appendFormat:@"<tr><td class=p>%@</td><td class=n>%@</td><td>%@</td>"
                               "<td>%@</td><td>%@</td><td>%@</td></tr>",
                               ESPNHTMLEscape(seed), ESPNHTMLEscape(abbr),
                               ESPNHTMLEscape(wins ?: @"-"), ESPNHTMLEscape(losses ?: @"-"),
                               ESPNHTMLEscape(pct ?: @"-"), ESPNHTMLEscape(behind)];
        }
        [body appendString:@"</table>"];
    }
    if (!wroteTable)
        [body appendString:@"<div class=none>ESPN has no standings for this sport yet.</div>"];
    return ESPNBoxScorePageWidth(@"Standings", body, width);
}

static NSString *ESPNStandingsHTML(NSData *json) {
    return ESPNStandingsHTMLWidth(json, 0);
}
