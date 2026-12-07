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
    // app keeps inside "More Sports": the section lists MLB, NBA and NASCAR,
    // where the WNBA and the Premier League are one tap deeper. The row lifted
    // is the app's own, with its `format: dashboard` (what a tap opens and a
    // cell draws as), its `linkId`, its `uid` and its `context`, and only its
    // name is the section's.
    NSString *wide =
        @"{\"menu\":{\"contents\":["
         "{\"header\":\"\",\"contents\":[{\"name\":\"Home\",\"type\":\"item\"}]},"
         "{\"header\":\"Sports\",\"contents\":["
         "{\"name\":\"MLB\",\"type\":\"item\",\"link\":{\"uri\":\"sport=mlb\"}},"
         "{\"name\":\"NBA\",\"type\":\"item\",\"link\":{\"uri\":\"sport=nba\"}},"
         "{\"name\":\"NASCAR Cup Series\",\"type\":\"item\","
         "\"link\":{\"uri\":\"sport=auto&groupId=2\"}},"
         "{\"name\":\"More Sports\",\"type\":\"group\",\"children\":["
         "{\"header\":\"\",\"contents\":["
         "{\"name\":\"Basketball\",\"type\":\"group\",\"children\":["
         "{\"header\":\"\",\"contents\":["
         "{\"name\":\"NBA\",\"type\":\"item\",\"link\":{\"uri\":\"sport=nba\"}},"
         "{\"name\":\"WNBA\",\"type\":\"item\",\"link\":{\"deleteUri\":\"\","
         "\"type\":\"internal\",\"defaultFormat\":\"\",\"linkId\":\"wnba\","
         "\"format\":\"dashboard\",\"uri\":\"sport=wnba\"},"
         "\"uid\":\"59\",\"context\":\"sport\"}]}]},"
         "{\"name\":\"Soccer\",\"type\":\"group\",\"children\":["
         "{\"header\":\"\",\"contents\":["
         "{\"name\":\"English PL\",\"type\":\"item\",\"link\":{\"deleteUri\":\"\","
         "\"type\":\"internal\",\"defaultFormat\":\"\",\"linkId\":\"soccer-700\","
         "\"format\":\"dashboard\",\"uri\":\"sport=soccer&groupId=700\"},"
         "\"uid\":\"700\",\"context\":\"sport\"}]}]}]}]}]}]}}";
    NSArray *menuSports = [NSArray arrayWithObjects:
                           [NSDictionary dictionaryWithObjectsAndKeys:
                            @"NBA", @"title", @"", @"hoist", nil],
                           [NSDictionary dictionaryWithObjectsAndKeys:
                            @"WNBA", @"title", @"WNBA", @"hoist", nil],
                           [NSDictionary dictionaryWithObjectsAndKeys:
                            @"Premier League", @"title", @"English PL", @"hoist", nil],
                           // The app's own tree carries no such row.
                           [NSDictionary dictionaryWithObjectsAndKeys:
                            @"NCAAM", @"title", @"NCAAM All D1", @"hoist", nil],
                           nil];
    NSData *withSports = ESPNDrawerWithSports([wide dataUsingEncoding:NSUTF8StringEncoding],
                                               menuSports);
    NSArray *drawnRows = sportRows(withSports);
    expect([drawnRows count] == 6, @"the app's own rows, then the lifted ones");
    if ([drawnRows count] == 6) {
        expect([[ESPNStringValue([drawnRows objectAtIndex:0], @"name") copy]
                   isEqualToString:@"MLB"], @"the app's own rows keep their place");
        NSDictionary *wnba = [drawnRows objectAtIndex:3];
        expect([[ESPNStringValue(wnba, @"name") copy] isEqualToString:@"WNBA"],
               @"the WNBA is one of the drawer's rows");
        expect([[ESPNStringValue(wnba, @"type") copy] isEqualToString:@"item"],
               @"it is a row a tap opens");
        expect([[ESPNStringValue(ESPNDictValue(wnba, @"link"), @"format") copy]
                   isEqualToString:@"dashboard"], @"its link is the one a tap opens");
        expect([[ESPNStringValue(ESPNDictValue(wnba, @"link"), @"linkId") copy]
                   isEqualToString:@"wnba"], @"its linkId is the app's own");
        expect([[ESPNStringValue(wnba, @"uid") copy] isEqualToString:@"59"],
               @"its uid is the app's own");
        expect([[ESPNStringValue(wnba, @"context") copy] isEqualToString:@"sport"],
               @"it is drawn as a sport row");
        NSDictionary *league = [drawnRows objectAtIndex:4];
        expect([[ESPNStringValue(league, @"name") copy] isEqualToString:@"Premier League"],
               @"a row is named the section's way, not the submenu's");
        expect([[ESPNStringValue(ESPNDictValue(league, @"link"), @"uri") copy]
                   isEqualToString:@"sport=soccer&groupId=700"],
               @"its link is the app's own, group and all");
        expect([[ESPNStringValue([drawnRows objectAtIndex:5], @"name") copy]
                   isEqualToString:@"More Sports"],
               @"the Add Sport row is still the last one");
    }

    // A sport the section already carries is left alone, and a menu that has
    // been lifted once is not lifted again: the same call on its own answer
    // hands it back byte for byte.
    NSData *quiet = ESPNDrawerWithSports([wide dataUsingEncoding:NSUTF8StringEncoding],
                                          [NSArray arrayWithObjects:
                                           [NSDictionary dictionaryWithObjectsAndKeys:
                                            @"NBA", @"title", @"", @"hoist", nil],
                                           nil]);
    expect([sportRows(quiet) count] == 4, @"a sport the section lists is not lifted");
    expect([ESPNDrawerWithSports(withSports, menuSports) isEqualToData:withSports],
           @"a drawer already lifted is left as it is");

    // A device that ran 1.11.1 carries the tweak's own `item` row in its cached
    // menu: that row is dropped, and the app's own row takes its place.
    NSString *stale =
        @"{\"menu\":{\"contents\":["
         "{\"header\":\"Sports\",\"contents\":["
         "{\"name\":\"MLB\",\"type\":\"item\",\"link\":{\"uri\":\"sport=mlb\"}},"
         "{\"name\":\"NCAAF\",\"type\":\"item\",\"link\":{\"type\":\"internal\","
         "\"format\":\"item\",\"uri\":\"sport=ncaaf\"}},"
         "{\"name\":\"More Sports\",\"type\":\"group\",\"children\":["
         "{\"header\":\"\",\"contents\":["
         "{\"name\":\"Football\",\"type\":\"group\",\"children\":["
         "{\"header\":\"\",\"contents\":["
         "{\"name\":\"NCAAF All FBS (D1-A)\",\"type\":\"item\",\"link\":{"
         "\"type\":\"internal\",\"format\":\"dashboard\",\"linkId\":\"ncf-80\","
         "\"uri\":\"sport=ncf&groupId=80\"},\"uid\":\"23:80\",\"context\":\"sport\"}"
         "]}]}]}]}]}]}}";
    NSArray *staleRows =
        sportRows(ESPNDrawerWithSports([stale dataUsingEncoding:NSUTF8StringEncoding],
                                       [NSArray arrayWithObjects:
                                        [NSDictionary dictionaryWithObjectsAndKeys:
                                         @"NCAAF", @"title",
                                         @"NCAAF All FBS (D1-A)", @"hoist", nil],
                                        nil]));
    expect([staleRows count] == 3, @"the row 1.11.1 added is dropped");
    if ([staleRows count] == 3) {
        expect([[ESPNStringValue([staleRows objectAtIndex:1], @"name") copy]
                   isEqualToString:@"NCAAF"],
               @"the app's own row takes its place");
        expect([[ESPNStringValue(ESPNDictValue([staleRows objectAtIndex:1], @"link"), @"format") copy]
                   isEqualToString:@"dashboard"], @"and it is a row a tap opens");
    }

    if (failures) {
        printf("\n%d checks failed\n", failures);
        return 1;
    }
    printf("\nall checks passed\n");
    return 0;
}
