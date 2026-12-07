// The bar a notice is drawn as: under the status bar, over whatever is on
// screen, gone by itself.
//
// iOS hands a local notification to the app delegate instead of drawing it while
// the app is open, so the tweak draws its own bar for one of its own notices.
// UIKit only, and one copy per binary that includes it: the two dylibs and the
// Settings bundle.

#import <UIKit/UIKit.h>

static UIWindow *sESPNNoticeBar = nil;

static void ESPNShowNotice(NSString *text) {
    if (![text length]) return;
    if (sESPNNoticeBar) { [sESPNNoticeBar setHidden:YES]; sESPNNoticeBar = nil; }

    // Its own window, not a view in the app's: the app lays its own views out
    // again on every tab change, and a bar put among them would be moved.
    //
    // The bounds of the app's own window, not the screen's: the screen is
    // always the portrait frame, so a bar made from it was drawn down the left
    // edge of a landscape iPad, its text on its side (measured 2026-12-07).
    UIWindow *app = [[UIApplication sharedApplication] keyWindow];
    CGRect bounds = app ? [app bounds] : [[UIScreen mainScreen] bounds];
    UIWindow *window = [[UIWindow alloc] initWithFrame:bounds];
    window.windowLevel = UIWindowLevelAlert;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;   // the bar is read, never tapped

    CGFloat width = CGRectGetWidth([window bounds]);
    // Below the status bar, not over it: the clock and the battery are there to
    // be read too, and the bar would cover them at y 8.
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(10, 22, width - 20, 50)];
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    bar.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.94];

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(12, 4, width - 44, 42)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont boldSystemFontOfSize:15];
    label.numberOfLines = 2;
    label.text = text;
    [bar addSubview:label];
    [window addSubview:bar];
    [window setHidden:NO];
    sESPNNoticeBar = window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [window setHidden:YES];
        if (sESPNNoticeBar == window) sESPNNoticeBar = nil;
    });
}
