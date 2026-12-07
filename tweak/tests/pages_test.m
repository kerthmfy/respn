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

    // The drawer's Sports section gets the row of every sport the app never
    // listed: the WNBA has a board (measured 2026-12-07: `dashboard?sport=wnba`
    // answers 200 with a WNBA board) where the app's own list is MLB, NFL, NBA,
    // NHL, PGA Tour, NASCAR and its Add Sport row, so its board could not be
    // opened at all. The new rows are `item` rows like the app's own, and the
    // Add Sport row stays last.
    NSString *wide =
        @"{\"menu\":{\"contents\":["
         "{\"header\":\"\",\"contents\":[{\"name\":\"Home\",\"type\":\"item\"}]},"
         "{\"header\":\"Sports\",\"contents\":["
         "{\"name\":\"MLB\",\"type\":\"item\",\"link\":{\"uri\":\"sport=mlb\"}},"
         "{\"name\":\"NBA\",\"type\":\"item\",\"link\":{\"uri\":\"sport=nba\"}},"
         "{\"name\":\"NASCAR Cup Series\",\"type\":\"item\","
         "\"link\":{\"uri\":\"sport=auto&groupId=2\"}},"
         "{\"name\":\"More Sports\",\"type\":\"group\"}]}]}}";
    NSArray *menuLeagues = [NSArray arrayWithObjects:
                            [NSDictionary dictionaryWithObjectsAndKeys:
                             @"nba", @"slug", @"NBA", @"title", nil],
                            [NSDictionary dictionaryWithObjectsAndKeys:
                             @"wnba", @"slug", @"WNBA", @"title", nil],
                            [NSDictionary dictionaryWithObjectsAndKeys:
                             @"auto", @"slug", @"NASCAR Cup Series", @"title", nil],
                            nil];
    NSData *withSports = ESPNDrawerWithSports([wide dataUsingEncoding:NSUTF8StringEncoding],
                                               menuLeagues);
    NSArray *drawnRows = sportRows(withSports);
    expect([drawnRows count] == 5, @"the sports are the app's own, then the missing ones");
    if ([drawnRows count] == 5) {
        expect([[ESPNStringValue([drawnRows objectAtIndex:0], @"name") copy]
                   isEqualToString:@"MLB"], @"the app's own rows keep their place");
        expect([[ESPNStringValue([drawnRows objectAtIndex:3], @"name") copy]
                   isEqualToString:@"WNBA"], @"the WNBA is one of the drawer's rows");
        expect([[ESPNStringValue([drawnRows objectAtIndex:3], @"type") copy]
                   isEqualToString:@"item"], @"it is a row a tap opens");
        expect([[ESPNStringValue(ESPNDictValue([drawnRows objectAtIndex:3], @"link"), @"uri") copy]
                   isEqualToString:@"sport=wnba"],
               @"its link is the WNBA board");
        expect([[ESPNStringValue([drawnRows objectAtIndex:4], @"name") copy]
                   isEqualToString:@"More Sports"],
               @"the Add Sport row is still the last one");
    }

    NSData *quiet = ESPNDrawerWithSports([wide dataUsingEncoding:NSUTF8StringEncoding],
                                          [NSArray arrayWithObjects:
                                           [NSDictionary dictionaryWithObjectsAndKeys:
                                            @"nba", @"slug", @"NBA", @"title", nil],
                                           // Its own NASCAR row carries the group.
                                           [NSDictionary dictionaryWithObjectsAndKeys:
                                            @"auto", @"slug", @"NASCAR Cup Series", @"title", nil],
                                           nil]);
    expect([sportRows(quiet) count] == 4, @"a sport the drawer already lists is not added");

    if (failures) {
        printf("\n%d checks failed\n", failures);
        return 1;
    }
    printf("\nall checks passed\n");
    return 0;
}
