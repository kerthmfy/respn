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

    if (failures) {
        printf("\n%d checks failed\n", failures);
        return 1;
    }
    printf("\nall checks passed\n");
    return 0;
}
