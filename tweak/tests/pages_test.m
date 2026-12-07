// Checks the clip page the tweak draws for a tapped video: one play button,
// the video's own, and the full-screen ask. Build and run on the Mac:
//
//   clang -fobjc-arc -framework Foundation tweak/tests/pages_test.m -o /tmp/pt && /tmp/pt
//
// It is not compiled into the tweak (Theos only globs the tweak directory
// itself, and this lives in tests/). The header keeps its UIKit helpers for the
// device only, so the page builders build here as they are.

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

static BOOL has(NSString *page, NSString *part) {
    return [page rangeOfString:part].location != NSNotFound;
}

static NSString *const kClip =
    @"{\"videos\":[{\"headline\":\"LeBron's best\",\"description\":\"A clip.\","
     "\"posterImages\":{\"default\":{\"href\":\"https://a.espncdn.com/p.jpg\"}},"
     "\"links\":{\"source\":{\"HLS\":{\"href\":\"https://media.video-cdn.espn.com/hls/master.m3u8\"}}}}]}";

// One row of the app's own drawer tree, as its cached menu carries it on the
// iPad (2026-12-07): the link a tap opens, its linkId, the sport's uid and the
// context a cell draws it by.
static NSDictionary *appRow(NSString *name, NSString *uid, NSString *linkId,
                            NSString *uri) {
    return [NSDictionary dictionaryWithObjectsAndKeys:
            name, @"name",
            @"item", @"type",
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"", @"deleteUri", @"internal", @"type", @"", @"defaultFormat",
             @"dashboard", @"format", linkId, @"linkId", uri, @"uri", nil], @"link",
            uid, @"uid", @"sport", @"context",
            nil];
}

// A menu group, which is what the app's own drawer nests its rows in.
static NSDictionary *groupOf(NSString *header, NSArray *rows) {
    return [NSDictionary dictionaryWithObjectsAndKeys:
            header, @"header", rows, @"contents", nil];
}

// A drawer payload's Sports section, by its own header: the first section has
// none, and taking that one would add nothing at all.
static NSArray *sportRows(NSData *menu) {
    id root = [NSJSONSerialization JSONObjectWithData:menu options:0 error:NULL];
    NSArray *sections = ESPNArrayValue(ESPNDictValue(root, @"menu"), @"contents");
    for (NSDictionary *section in sections) {
        NSString *header = ESPNStringValue(section, @"header");
        if ([header length] && [header caseInsensitiveCompare:@"Sports"] == NSOrderedSame)
            return ESPNArrayValue(section, @"contents");
    }
    return nil;
}

int main(void) {
    NSString *page = ESPNVideoHTML([kClip dataUsingEncoding:NSUTF8StringEncoding]);

    expect(has(page, @"<video id=v controls"), @"the video keeps its own control");
    expect(!has(page, @"<a class=play"), @"the page draws no button of its own");
    expect(has(page, @"v.webkitEnterFullScreen()"),
           @"a clip the view starts inline asks for full screen");
    expect(has(page, @"poster=\"http://a.espncdn.com/p.jpg\""),
           @"the poster is asked for over http");
    expect(has(page, @"src=\"http://media.video-cdn.espn.com/hls/master.m3u8\""),
           @"the clip is asked for over http");
    expect(has(page, @"<h2>LeBron"), @"the headline is drawn");

    NSString *none = ESPNVideoHTML(nil);
    expect(has(none, @"The clip has no playable copy") ||
           has(none, @"This clip has no playable copy"),
           @"a clip with no source says so");
    expect(!has(none, @"<video"), @"a clip with no source draws no player");

    // The drawer's Favorite Sports bar is dead, and it is removed: its rows are
    // the app's own personalization links, which the app never answers signed
    // out (measured 2026-12-07: the section drew as a bar with nothing under
    // it). It goes whether the menu names it (`mysports`) or only heads it
    // "Favorite Sports", and every other section keeps its place.
    NSString *menu =
        @"{\"menu\":{\"contents\":["
         "{\"header\":\"\",\"contents\":[{\"name\":\"Home\",\"type\":\"item\"}]},"
         "{\"header\":\"Favorite Sports\",\"name\":\"mysports\",\"contents\":[]},"
         "{\"header\":\"Sports\",\"contents\":["
         "{\"name\":\"MLB\",\"link\":{\"uri\":\"sport=mlb\"}},"
         "{\"name\":\"NBA\",\"link\":{\"uri\":\"sport=nba\"}}]},"
         "{\"header\":\"Favorite Sports\",\"contents\":[]}]}}";
    NSData *pruned = ESPNDrawerWithoutFavouriteSports([menu dataUsingEncoding:NSUTF8StringEncoding]);
    id root = [NSJSONSerialization JSONObjectWithData:pruned options:0 error:NULL];
    NSArray *sections = ESPNArrayValue(ESPNDictValue(root, @"menu"), @"contents");
    expect([sections count] == 2, @"the Favorite Sports bar is removed, and only it");
    if ([sections count] == 2) {
        expect([[ESPNStringValue([sections objectAtIndex:1], @"header") copy]
                   isEqualToString:@"Sports"],
               @"the Sports rows keep their place");
    }

    // A drawer that carries no favourite section is left byte for byte as it
    // came, so a menu the app drew itself is never rewritten.
    NSString *plainMenu =
        @"{\"menu\":{\"contents\":["
         "{\"header\":\"\",\"contents\":[{\"name\":\"Home\",\"type\":\"item\"}]},"
         "{\"header\":\"Sports\",\"contents\":["
         "{\"name\":\"MLB\",\"link\":{\"uri\":\"sport=mlb\"}}]}]}}";
    NSData *plain = [plainMenu dataUsingEncoding:NSUTF8StringEncoding];
    expect([ESPNDrawerWithoutFavouriteSports(plain) isEqualToData:plain],
           @"a drawer with no Favorite Sports bar is left as it is");

    // The drawer's Sports section gets the app's own row for every sport the
    // app keeps inside "More Sports". The rows below are the app's own, copied
    // from its cached menu on the iPad (2026-12-07): a tap reads `link.format`
    // (`dashboard`), the cell reads `uid` and `context`, and the tweak changes
    // nothing of it but the name.
    NSArray *lifted = [NSArray arrayWithObjects:
        // shown name, the app's own name in the tree, uid, linkId, uri
        [NSArray arrayWithObjects:@"WNBA", @"WNBA", @"59", @"wnba",
         @"sport=wnba", nil],
        [NSArray arrayWithObjects:@"NCAAF", @"NCAAF All FBS (D1-A)", @"23:80",
         @"ncf-80", @"sport=ncf&groupId=80", nil],
        [NSArray arrayWithObjects:@"NCAAM", @"NCAAM All D1", @"41:50",
         @"ncb-50", @"sport=ncb&groupId=50", nil],
        [NSArray arrayWithObjects:@"MLS", @"MLS", @"770", @"soccer-770",
         @"sport=soccer&groupId=770", nil],
        [NSArray arrayWithObjects:@"Premier League", @"English PL", @"700",
         @"soccer-700", @"sport=soccer&groupId=700", nil],
        [NSArray arrayWithObjects:@"LaLiga", @"Spanish LALIGA", @"740",
         @"soccer-740", @"sport=soccer&groupId=740", nil],
        [NSArray arrayWithObjects:@"Formula 1", @"Formula 1", @"2000:6",
         @"auto-6", @"sport=auto&groupId=6", nil],
        nil];

    NSMutableArray *treeRows = [NSMutableArray array];
    NSMutableArray *wanted = [NSMutableArray array];
    for (NSArray *entry in lifted) {
        [treeRows addObject:appRow([entry objectAtIndex:1], [entry objectAtIndex:2],
                                   [entry objectAtIndex:3], [entry objectAtIndex:4])];
        [wanted addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                           [entry objectAtIndex:0], @"title",
                           [entry objectAtIndex:1], @"hoist", nil]];
    }
    // The app's own tree is what its "More Sports" row holds: the sport groups
    // (Football, Basketball, …) and, one group down, the college boards, exactly
    // as the iPad's cached menu nests them.
    NSDictionary *college = [NSDictionary dictionaryWithObjectsAndKeys:
        @"NCAA Men's Basketball", @"name", @"group", @"type",
        [NSArray arrayWithObjects:groupOf(@"", [NSArray arrayWithObjects:
            [treeRows objectAtIndex:1], [treeRows objectAtIndex:2], nil]), nil],
        @"children", nil];
    NSDictionary *tree = groupOf(@"", [NSArray arrayWithObjects:
        [NSDictionary dictionaryWithObjectsAndKeys:
         @"Basketball", @"name", @"group", @"type",
         [NSArray arrayWithObjects:groupOf(@"", [NSArray arrayWithObjects:
            [treeRows objectAtIndex:0], college, nil]), nil], @"children", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:
         @"Soccer", @"name", @"group", @"type",
         [NSArray arrayWithObjects:groupOf(@"", [NSArray arrayWithObjects:
            [treeRows objectAtIndex:3], [treeRows objectAtIndex:4],
            [treeRows objectAtIndex:5], nil]), nil], @"children", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:
         @"Auto Racing", @"name", @"group", @"type",
         [NSArray arrayWithObjects:groupOf(@"", [NSArray arrayWithObjects:
            [treeRows objectAtIndex:6], nil]), nil], @"children", nil],
        nil]);

    NSDictionary *drawer = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:[NSArray arrayWithObjects:
        groupOf(@"", [NSArray arrayWithObjects:
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"Home", @"name", @"item", @"type", nil], nil]),
        groupOf(@"Sports", [NSArray arrayWithObjects:
            appRow(@"MLB", @"10", @"mlb", @"sport=mlb"),
            appRow(@"NBA", @"46", @"nba", @"sport=nba"),
            appRow(@"NASCAR Cup Series", @"2000:2", @"auto-2", @"sport=auto&groupId=2"),
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"More Sports", @"name", @"group", @"type",
             [NSArray arrayWithObjects:tree, nil], @"children", nil],
            nil]),
        nil] forKey:@"contents"] forKey:@"menu"];
    NSData *drawerData = [NSJSONSerialization dataWithJSONObject:drawer options:0 error:NULL];

    NSArray *rows = sportRows(ESPNDrawerWithSports(drawerData, wanted));
    expect([rows count] == 11, @"the app's own three, the seven lifted, More Sports");
    for (NSUInteger i = 0; i < [lifted count] && 3 + i < [rows count]; i++) {
        NSArray *entry = [lifted objectAtIndex:i];
        NSDictionary *row = [rows objectAtIndex:3 + i];
        NSDictionary *link = ESPNDictValue(row, @"link");
        NSString *title = [entry objectAtIndex:0];
        NSString *shown = [NSString stringWithFormat:@"%@ is a row of the section", title];
        expect([[ESPNStringValue(row, @"name") copy] isEqualToString:title], shown);
        shown = [NSString stringWithFormat:@"%@ is an item row", title];
        expect([[ESPNStringValue(row, @"type") copy] isEqualToString:@"item"], shown);
        shown = [NSString stringWithFormat:@"%@ keeps the app's own dashboard link", title];
        expect([[ESPNStringValue(link, @"format") copy] isEqualToString:@"dashboard"], shown);
        shown = [NSString stringWithFormat:@"%@ keeps its own board, group and all", title];
        expect([[ESPNStringValue(link, @"uri") copy]
                   isEqualToString:[entry objectAtIndex:4]], shown);
        shown = [NSString stringWithFormat:@"%@ keeps the app's own linkId", title];
        expect([[ESPNStringValue(link, @"linkId") copy]
                   isEqualToString:[entry objectAtIndex:3]], shown);
        shown = [NSString stringWithFormat:@"%@ keeps the app's own uid", title];
        expect([[ESPNStringValue(row, @"uid") copy]
                   isEqualToString:[entry objectAtIndex:2]], shown);
        shown = [NSString stringWithFormat:@"%@ is still a sport row", title];
        expect([[ESPNStringValue(row, @"context") copy] isEqualToString:@"sport"], shown);
        shown = [NSString stringWithFormat:@"%@ keeps its link's own keys", title];
        expect([[ESPNStringValue(link, @"type") copy] isEqualToString:@"internal"] &&
               [ESPNStringValue(link, @"deleteUri") isEqualToString:@""] &&
               [ESPNStringValue(link, @"defaultFormat") isEqualToString:@""], shown);
    }
    if ([rows count] == 11) {
        expect([[ESPNStringValue([rows objectAtIndex:0], @"name") copy]
                   isEqualToString:@"MLB"], @"the app's own rows keep their place");
        expect([[ESPNStringValue([rows objectAtIndex:2], @"name") copy]
                   isEqualToString:@"NASCAR Cup Series"], @"the app's own last row stays");
        expect([[ESPNStringValue([rows objectAtIndex:10], @"name") copy]
                   isEqualToString:@"More Sports"], @"the Add Sport row is still last");
    }

    // Lifting it again changes nothing, and a drawer that never had the rows is
    // handed back as it came.
    NSData *once = ESPNDrawerWithSports(drawerData, wanted);
    expect([ESPNDrawerWithSports(once, wanted) isEqualToData:once],
           @"a drawer already lifted is left as it is");
    NSData *bare = [NSJSONSerialization dataWithJSONObject:drawer options:0 error:NULL];
    expect([sportRows(ESPNDrawerWithSports(bare, [NSArray arrayWithObjects:
                                                   [NSDictionary dictionaryWithObjectsAndKeys:
                                                    @"NBA", @"title", @"", @"hoist", nil],
                                                   nil])) count] == 4,
           @"a sport the section lists is not lifted");

    // A device that ran 1.11.1 carries the tweak's own `format: item` rows in
    // its cached menu: they are dropped, and the app's own rows take their place.
    NSMutableArray *staleRows = [NSMutableArray array];
    for (NSArray *entry in lifted)
        [staleRows addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                              [entry objectAtIndex:0], @"name",
                              @"item", @"type",
                              [NSDictionary dictionaryWithObjectsAndKeys:
                               @"internal", @"type", @"item", @"format",
                               [entry objectAtIndex:4], @"uri", nil], @"link",
                              nil]];
    NSMutableArray *staleContents = [NSMutableArray arrayWithObjects:
        appRow(@"MLB", @"10", @"mlb", @"sport=mlb"), nil];
    [staleContents addObjectsFromArray:staleRows];
    [staleContents addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                              @"More Sports", @"name", @"group", @"type",
                              [NSArray arrayWithObjects:tree, nil], @"children", nil]];
    NSDictionary *staleMenu = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:[NSArray arrayWithObjects:
            groupOf(@"", [NSArray arrayWithObjects:
                [NSDictionary dictionaryWithObjectsAndKeys:
                 @"Home", @"name", @"item", @"type", nil], nil]),
            [NSDictionary dictionaryWithObjectsAndKeys:
             @"Sports", @"header", staleContents, @"contents", nil],
            nil] forKey:@"contents"] forKey:@"menu"];
    NSData *staleData = [NSJSONSerialization dataWithJSONObject:staleMenu options:0 error:NULL];
    NSArray *migrated = sportRows(ESPNDrawerWithSports(staleData, wanted));
    expect([migrated count] == 9, @"the rows 1.11.1 built are dropped, the app's are lifted");
    if ([migrated count] == 9)
        expect([[ESPNStringValue([migrated objectAtIndex:8], @"name") copy]
                   isEqualToString:@"More Sports"], @"nothing is left after the Add Sport row");

    if (failures) {
        printf("\n%d checks failed\n", failures);
        return 1;
    }
    printf("\nall checks passed\n");
    return 0;
}
