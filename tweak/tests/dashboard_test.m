// Checks what the iPad's board and its section refreshes are handed: the live
// headlines, the live clips, and exactly one section back for a section.
// Build and run on the Mac:
//
//   clang -fobjc-arc -framework Foundation tweak/tests/dashboard_test.m -o /tmp/dt && /tmp/dt
//
// It is not compiled into the tweak (Theos only globs the tweak directory
// itself, and this lives in tests/). The payloads are the shapes the app asked
// for on 2026-12-07, trimmed to what the builder reads.

#import <Foundation/Foundation.h>
#import "../ESPNPages.h"

static int failures = 0;

static void expect(BOOL yes, NSString *what) {
    if (yes) {
        printf("ok   %s\n", [what UTF8String]);
        return;
    }
    printf("FAIL %s\n", [what UTF8String]);
    failures++;
}

static NSData *json(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSArray *sectionsOf(NSData *payload) {
    id root = [NSJSONSerialization JSONObjectWithData:payload options:0 error:NULL];
    return ESPNArrayValue(ESPNDictValue(root, @"dashboard"), @"sections");
}

static NSArray *itemsOf(NSDictionary *section) {
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *body in ESPNArrayValue(section, @"contents"))
        [items addObjectsFromArray:ESPNArrayValue(body, @"contents")];
    return items;
}

// One section in the app's own shape, with the items it was measured with.
static NSData *oneSection(NSString *type, NSString *header, NSArray *items) {
    NSMutableString *payload = [NSMutableString stringWithFormat:
        @"{\"dashboard\":{\"sections\":[{\"type\":\"%@\",\"header\":\"%@\","
         "\"contents\":[{\"sort\":\"itemDate\",\"contents\":[", type, header];
    for (NSString *item in items) {
        if (![payload hasSuffix:@"["]) [payload appendString:@","];
        [payload appendString:item];
    }
    [payload appendString:@"]}]}]}}"];
    return json(payload);
}

// One item of each kind, as the app's payload carried it.
static NSString *const kVideoItem =
    @"{\"duration\":\"(0:24)\",\"image\":{\"uri\":\"https://media.video-cdn.espn.com"
     "/images/wsc/2026/1206/aaaa/aaaa.jpg\"},"
     "\"link\":{\"type\":\"internal\",\"format\":\"video\",\"uri\":\"vid=1&appsrc=sc\"},"
     "\"itemDate\":\"2026-12-06T01:58:10Z\",\"headline\":\"Stale clip\",\"id\":\"1\"}";

static NSString *const kStoryItem =
    @"{\"link\":{\"type\":\"internal\",\"format\":\"story\",\"uri\":\"storyId=2&appsrc=sc\"},"
     "\"description\":\"A July 2015 story.\",\"itemDate\":\"2015-07-15T22:07:43Z\","
     "\"linkText\":\"Old headline\",\"lastModified\":\"Wednesday, July 15, 2015\","
     "\"id\":\"2\"}";

static NSString *const kFactsItem =
    @"{\"lastModified\":\"TAP FOR MORE FACTS\",\"headline\":\"Coors Light Cold Hard Facts\","
     "\"description\":\"The Spurs' loss Monday snapped an eight-game win streak.\","
     "\"link\":{\"type\":\"internal\",\"format\":\"\",\"uri\":\"http://m.espn.com/general/facts\"}}";

int main(void) {
    NSData *clips = json(
        @"{\"videos\":["
         "{\"id\":50707482,\"headline\":\"Live one\",\"description\":\"Live one.\","
         "\"lastModified\":\"2026-12-06T22:15:52Z\",\"duration\":78,"
         "\"posterImages\":{\"default\":{\"href\":\"https://espnmedia-cdn.akamaized.net"
         "/espn/media/common/wsc/2026/1206/bbbb/bbbb_default.jpg\"}}},"
         "{\"id\":50707481,\"headline\":\"Live two\",\"duration\":45}]}");
    NSData *news = json(
        @"{\"articles\":["
         "{\"id\":\"9\",\"headline\":\"Live story\",\"description\":\"Live story.\","
         "\"published\":\"2026-12-06T16:08:47Z\"},"
         "{\"id\":\"8\",\"headline\":\"Second live story\","
         "\"published\":\"2026-12-06T07:04:36Z\"}]}");

    // A videos section refresh: the stale list is replaced by the live clips,
    // their posters on the CDN copy, and one section comes back.
    NSData *videoSection = oneSection(@"videos", @"Videos",
        [NSArray arrayWithObject:kVideoItem]);
    NSData *rebuilt = ESPNDashboardWithHeadlines(videoSection, nil, clips, @"nba", YES);
    NSArray *sections = sectionsOf(rebuilt);
    expect([sections count] == 1, @"a videos refresh keeps one section");
    NSArray *items = [sections count] ? itemsOf([sections objectAtIndex:0]) : nil;
    expect([items count] == 2, @"the live clips replace the stale list");
    if ([items count] == 2) {
        NSDictionary *first = [items objectAtIndex:0];
        NSString *image = ESPNStringValue(ESPNDictValue(first, @"image"), @"uri");
        expect([image hasPrefix:@"http://espnmedia-cdn.akamaized.net/"],
               @"a live clip's poster is on the CDN copy");
        expect([ESPNStringValue(first, @"duration") isEqualToString:@"(1:18)"],
               @"a clip's seconds print as the app's own length");
        expect([ESPNStringValue(first, @"itemDate") isEqualToString:@"2026-12-06T22:15:52Z"],
               @"the live clip's date is kept");
        NSString *link = ESPNStringValue(ESPNDictValue(first, @"link"), @"uri");
        expect([link hasPrefix:@"vid=50707482"], @"the clip's id is in its link");
    }

    // The same section with no clips: the posters are pointed at the CDN copy.
    NSData *posters = ESPNDashboardWithHeadlines(videoSection, nil, nil, @"nba", YES);
    sections = sectionsOf(posters);
    items = [sections count] ? itemsOf([sections objectAtIndex:0]) : nil;
    NSString *poster = [items count]
        ? ESPNStringValue(ESPNDictValue([items objectAtIndex:0], @"image"), @"uri") : nil;
    expect([poster hasPrefix:@"http://espnmedia-cdn.akamaized.net/"],
           @"a stale video's poster is pointed at the CDN copy");

    // A headlines section refresh: the July 2015 stories and the Cold Hard
    // Facts cell go, the live stories come, and one section comes back.
    NSData *headlineSection = oneSection(@"headlines", @"Headlines",
        [NSArray arrayWithObjects:kStoryItem, kFactsItem, nil]);
    rebuilt = ESPNDashboardWithHeadlines(headlineSection, news, nil, @"nba", YES);
    sections = sectionsOf(rebuilt);
    expect([sections count] == 1, @"a headlines refresh keeps one section");
    items = [sections count] ? itemsOf([sections objectAtIndex:0]) : nil;
    expect([items count] == 2, @"the live stories replace the 2015 ones");
    if ([items count]) {
        NSDictionary *first = [items objectAtIndex:0];
        expect([ESPNStringValue(first, @"itemDate") isEqualToString:@"2026-12-06T16:08:47Z"],
               @"a live story's date is the live one");
        expect(![ESPNStringValue(first, @"linkText") isEqualToString:@"Coors Light Cold Hard Facts"],
               @"the Cold Hard Facts cell is gone");
    }

    // A board with no Headlines section gets one; a section never does.
    NSMutableString *board = [NSMutableString stringWithString:
        @"{\"dashboard\":{\"sections\":[{\"type\":\"videos\",\"header\":\"Videos\","
         "\"contents\":[{\"sort\":\"itemDate\",\"contents\":["];
    [board appendString:kVideoItem];
    [board appendString:@"]}]}]}}"];
    sections = sectionsOf(ESPNDashboardWithHeadlines(json(board), news, clips, @"nba", NO));
    expect([sections count] == 2, @"a board without headlines gets one");
    sections = sectionsOf(ESPNDashboardWithHeadlines(videoSection, news, clips, @"nba", YES));
    expect([sections count] == 1, @"a section never gets a headlines one bolted on");

    // A scores section is handed back as it arrived: it is refreshed every
    // 31 s, and it wants neither the news nor the clips.
    NSData *scores = oneSection(@"events", @"Scores",
        [NSArray arrayWithObject:@"{\"id\":\"1\"}"]);
    NSData *untouched = ESPNDashboardWithHeadlines(scores, news, clips, @"nba", YES);
    expect([untouched isEqualToData:scores], @"a scores section is left alone");

    // The board's subNav.current is the day the app lights, and the app lights
    // a day behind it: on the iPhone on 2026-12-22, a board reading
    // 2026-12-22T08:00:00Z lit DEC 21, and one reading 2026-12-23T08:00:00Z lit
    // DEC 22. The board dialled is the day before the label tapped, so it is
    // moved two days on and the day lit is the label tapped.
    NSString *dayBoard =
        @"{\"dashboard\":{\"subNav\":{\"current\":\"2026-12-22T08:00:00Z\","
         "\"minYear\":\"1994\",\"maxYear\":2027,\"type\":\"day\"},"
         "\"sections\":[]}}";
    NSData *boardData = [dayBoard dataUsingEncoding:NSUTF8StringEncoding];
    NSData *lit = ESPNDashboardWithLocalDay(boardData, 480, 2);
    id litRoot = [NSJSONSerialization JSONObjectWithData:lit options:0 error:NULL];
    expect([[ESPNStringValue(ESPNDictValue(ESPNDictValue(litRoot, @"dashboard"), @"subNav"),
                              @"current") copy] isEqualToString:@"2026-12-24T08:00:00Z"],
           @"the board's day is moved two days on");
    expect([ESPNDashboardWithLocalDay(boardData, -300, 2) isEqualToData:boardData],
           @"west of UTC the board's day is left alone");
    // A soccer board's day is moved one day on: its date is the day of the
    // game itself, so the label tapped is lit, not the day after it.
    NSData *soccer = ESPNDashboardWithLocalDay(boardData, 480, 1);
    id soccerRoot = [NSJSONSerialization JSONObjectWithData:soccer options:0 error:NULL];
    expect([[ESPNStringValue(ESPNDictValue(ESPNDictValue(soccerRoot, @"dashboard"), @"subNav"),
                              @"current") copy] isEqualToString:@"2026-12-23T08:00:00Z"],
           @"a soccer board's day is moved one day on");
    // The iPad's dated board reads 17:00Z (01:00 the next day in PHT), and a
    // soccer board's date is the day of its games: nine hours back keeps the
    // local day, 08:00Z, 16:00 in PHT.
    NSString *lateBoard =
        @"{\"dashboard\":{\"subNav\":{\"current\":\"2026-12-26T17:00:00Z\","
         "\"minYear\":\"1994\",\"maxYear\":2027,\"type\":\"day\"},"
         "\"sections\":[]}}";
    NSData *lateData = [lateBoard dataUsingEncoding:NSUTF8StringEncoding];
    NSData *soccerDay = ESPNDashboardWithSoccerDay(lateData);
    id soccerDayRoot = [NSJSONSerialization JSONObjectWithData:soccerDay options:0 error:NULL];
    expect([[ESPNStringValue(ESPNDictValue(ESPNDictValue(soccerDayRoot, @"dashboard"), @"subNav"),
                              @"current") copy] isEqualToString:@"2026-12-26T08:00:00Z"],
           @"the iPad's soccer board lights the date asked");
    expect([[ESPNStringValue(ESPNDictValue(ESPNDictValue(
                [NSJSONSerialization JSONObjectWithData:
                    ESPNDashboardWithSoccerDay(boardData) options:0 error:NULL],
                @"dashboard"), @"subNav"), @"current") copy]
               isEqualToString:@"2026-12-21T23:00:00Z"],
           @"an 08:00Z board keeps its local day nine hours back");

    // The iPad's board is its payload's sections side by side, and STANDINGS is
    // a `webview` section whose url is the board's own standings route. The
    // app's payload carries it for most boards and leaves it out for others
    // (measured 2026-12-07: NCAAF has none), so a board without one gets it.
    NSDictionary *bare = [NSJSONSerialization JSONObjectWithData:
        [@"{\"dashboard\":{\"header\":\"NCAAF FBS (D1-A)\",\"sections\":["
         "{\"type\":\"events\",\"header\":\"Scores\"}]}}"
         dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    NSData *bareData = [NSJSONSerialization dataWithJSONObject:bare options:0 error:NULL];
    NSData *withStandings = ESPNDashboardWithStandings(bareData, @"sport=ncf&groupId=80");
    id standingsRoot = [NSJSONSerialization JSONObjectWithData:withStandings options:0 error:NULL];
    NSArray *lifted = ESPNArrayValue(ESPNDictValue(standingsRoot, @"dashboard"), @"sections");
    expect([lifted count] == 2, @"a board without a standings panel gets one");
    if ([lifted count] == 2) {
        NSDictionary *panel = [lifted objectAtIndex:1];
        expect([[ESPNStringValue(panel, @"type") copy] isEqualToString:@"webview"],
               @"it is the app's own kind of panel");
        expect([[ESPNStringValue(panel, @"header") copy] isEqualToString:@"Standings"],
               @"headed the app's own way");
        expect([[ESPNStringValue(panel, @"url") copy]
                   isEqualToString:@"http://scores.espn.com/allsports/scorecenter/"
                                   "standings/build?sport=ncf&groupId=80"],
               @"and asks the board's own standings");
    }
    NSData *already = ESPNDashboardWithStandings(
        [@"{\"dashboard\":{\"sections\":[{\"type\":\"webview\","
         "\"header\":\"Standings\",\"url\":\"x\"}]}}"
         dataUsingEncoding:NSUTF8StringEncoding], @"sport=nba");
    expect([already isEqualToData:
            [@"{\"dashboard\":{\"sections\":[{\"type\":\"webview\","
             "\"header\":\"Standings\",\"url\":\"x\"}]}}"
             dataUsingEncoding:NSUTF8StringEncoding]],
           @"a board that has one is left as it is");

    // A game's own `buttons` array: tickets and PickCenter leave the app, and a
    // watch link is a video page that is just as dead, so only the tweak's own
    // gamecast link is kept (the iPad has no button-bar class to hook).
    NSDictionary *game = [NSJSONSerialization JSONObjectWithData:
        [@"{\"dashboard\":{\"sections\":[{\"header\":\"Scores\",\"type\":\"events\","
         "\"contents\":[{\"contents\":[{\"macroHeader\":\"PHI @ ATL\",\"buttons\":["
         "{\"text\":\"Recap\",\"link\":{\"format\":\"gamecast\",\"uri\":\"x\"}},"
         "{\"text\":\"Tickets\",\"link\":{\"format\":\"tickets\",\"uri\":\"y\"}},"
         "{\"text\":\"PickCenter\",\"link\":{\"share\":{}}},"
         "{\"text\":\"Watch\",\"link\":{\"format\":\"video\",\"uri\":\"z\"}}]}]}]}]}}"
         dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    NSData *gameData = [NSJSONSerialization dataWithJSONObject:game options:0 error:NULL];
    NSData *drawn = ESPNDashboardWithHeadlines(gameData, nil, nil, @"nba", NO);
    id gameRoot = [NSJSONSerialization JSONObjectWithData:drawn options:0 error:NULL];
    NSDictionary *section = [ESPNArrayValue(ESPNDictValue(gameRoot, @"dashboard"), @"sections") objectAtIndex:0];
    NSDictionary *event = [ESPNArrayValue([ESPNArrayValue(section, @"contents") objectAtIndex:0], @"contents") objectAtIndex:0];
    NSArray *buttons = ESPNArrayValue(event, @"buttons");
    expect([buttons count] == 1, @"only the gamecast button is left");
    if ([buttons count] == 1)
        expect([[ESPNStringValue([buttons objectAtIndex:0], @"text") copy]
                   isEqualToString:@"Recap"], @"and it is the recap one");

    if (failures) {
        printf("\n%d checks failed\n", failures);
        return 1;
    }
    printf("\nall checks passed\n");
    return 0;
}
