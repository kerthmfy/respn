// Settings > RE-SPN: the favourite teams, the two alerts, how often ESPN is
// asked, the board the iPad opens on, and the acknowledgement. The mark, the
// version and the credit stay where they were, in the first section's header.
//
// Everything here reads and writes the shared store (ESPNStore.h), the same one
// the two dylibs read: a switch thrown here applies at their next check.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "RESPNPreferences.h"
#import "ESPNStore.h"
#import "ESPNBanner.h"   // the bar the test notice is drawn as

@interface RESPNListController : PSListController
@end

// Kept by hand, not looked up by id: the footer of the favourites group carries
// the count, and it is rewritten when the page comes back from the team list.
static PSSpecifier *sFavouritesGroup = nil;

@implementation RESPNListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *list = [NSMutableArray array];

        PSSpecifier *favourites = [PSSpecifier emptyGroupSpecifier];
        [favourites setProperty:[self favouritesFooter] forKey:@"footerText"];
        sFavouritesGroup = favourites;
        [list addObject:favourites];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:@"Favourite Teams"
                                                      target:self set:NULL get:NULL
                                                      detail:NSClassFromString(@"RESPNLeaguesController")
                                                        cell:RESPNLinkCell edit:NULL]];

        PSSpecifier *alerts = [PSSpecifier emptyGroupSpecifier];
        [alerts setProperty:@"Game starts are handed to iOS, so they arrive even after "
                            "ScoreCenter is closed. Final scores are found while the app "
                            "is open. Both arrive as the device's own notifications.\n\n"
                            "The test notice is drawn here at once, and ScoreCenter "
                            "posts it at its next check; press Home to see it as the "
                            "phone's own one."
                     forKey:@"footerText"];
        [list addObject:alerts];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:@"Game start"
                                                      target:self
                                                         set:@selector(setStartAlerts:specifier:)
                                                         get:@selector(startAlerts:)
                                                      detail:NULL cell:RESPNSwitchCell edit:NULL]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:@"Final score"
                                                      target:self
                                                         set:@selector(setFinalAlerts:specifier:)
                                                         get:@selector(finalAlerts:)
                                                      detail:NULL cell:RESPNSwitchCell edit:NULL]];

        PSSpecifier *interval = [PSSpecifier preferenceSpecifierNamed:@"Check every"
                                                              target:self set:NULL get:NULL
                                                              detail:NSClassFromString(@"RESPNPickController")
                                                                cell:RESPNLinkCell edit:NULL];
        [interval setProperty:@"checkInterval" forKey:@"respnKey"];
        [list addObject:interval];

        PSSpecifier *test = [PSSpecifier preferenceSpecifierNamed:@"Send a test notice"
                                                          target:self set:NULL get:NULL
                                                          detail:NULL
                                                            cell:RESPNButtonCell edit:NULL];
        // Both keys: iOS 6's button cell and a later one read a different one,
        // and a button bound to neither does nothing at all when it is tapped.
        [test setProperty:@"sendTestNotice" forKey:@"buttonAction"];
        [test setProperty:@"sendTestNotice" forKey:@"action"];
        [list addObject:test];

        PSSpecifier *board = [PSSpecifier emptyGroupSpecifier];
        [board setProperty:@"The iPad opens on this board. Its drawer lists MLB, NFL, "
                           "NBA, NHL, PGA and NASCAR; a sport it does not list opens the "
                           "NBA board. The iPhone's Home lists every sport."
                    forKey:@"footerText"];
        [list addObject:board];
        PSSpecifier *sport = [PSSpecifier preferenceSpecifierNamed:@"Default sport"
                                                           target:self set:NULL get:NULL
                                                           detail:NSClassFromString(@"RESPNPickController")
                                                             cell:RESPNLinkCell edit:NULL];
        [sport setProperty:@"defaultSport" forKey:@"respnKey"];
        [list addObject:sport];

        PSSpecifier *days = [PSSpecifier preferenceSpecifierNamed:@"Days follow"
                                                           target:self set:NULL get:NULL
                                                           detail:NSClassFromString(@"RESPNPickController")
                                                             cell:RESPNLinkCell edit:NULL];
        [days setProperty:@"dayFollow" forKey:@"respnKey"];
        [list addObject:days];

        PSSpecifier *about = [PSSpecifier emptyGroupSpecifier];
        [about setProperty:@"Thank you for using RE-SPN! Hope you enjoyed it.\n\n"
                           "The ESPN ScoreCenter app and its data belong to ESPN. "
                           "This tweak is not affiliated with ESPN."
                    forKey:@"footerText"];
        [about setProperty:@1 forKey:@"footerAlignment"];   // centred
        [list addObject:about];

        _specifiers = list;
    }
    return _specifiers;
}

- (NSString *)favouritesFooter {
    NSInteger count = ESPNFavouriteCount();
    if (count == 0)
        return @"No favourite teams yet. Favourites are saved on this device; "
                "no ESPN account is needed.";
    return [NSString stringWithFormat:@"%ld favourite team%@, saved on this device. "
            "No ESPN account is needed.",
            (long)count, (count == 1) ? @"" : @"s"];
}

// The count changes while the team list is on screen, so the footer is rewritten
// each time this page is shown again.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!sFavouritesGroup) return;
    [sFavouritesGroup setProperty:[self favouritesFooter] forKey:@"footerText"];
    [self reload];
}

- (id)startAlerts:(PSSpecifier *)specifier {
    return [NSNumber numberWithBool:ESPNStartAlertsEnabled()];
}

- (void)setStartAlerts:(id)value specifier:(PSSpecifier *)specifier {
    ESPNSetStartAlertsEnabled([value boolValue]);
}

- (id)finalAlerts:(PSSpecifier *)specifier {
    return [NSNumber numberWithBool:ESPNFinalAlertsEnabled()];
}

- (void)setFinalAlerts:(id)value specifier:(PSSpecifier *)specifier {
    ESPNSetFinalAlertsEnabled([value boolValue]);
}

// A test notice of this page's own, through the same API the app's alerts use.
// ScoreCenter posts it at its next check, where its own bar is drawn: iOS hands
// a local notification to the app delegate instead of drawing it while the app is
// open, so one posted from here would be swallowed by Settings. The bar is also
// drawn here at once, so the tap says what the notice will look like.
- (void)sendTestNotice {
    NSString *text = @"RE-SPN test notice: a game start reads like this.";
    ESPNSetTestNoticeDue(YES);
    ESPNShowNotice(text);
}

#pragma mark - the mark and the credit

- (UIView *)headerView {
    CGFloat width = self.view.bounds.size.width;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 240)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];

    NSString *path = [[NSBundle bundleForClass:[self class]] pathForResource:@"logo" ofType:@"png"];
    UIImageView *logo = [[UIImageView alloc] initWithImage:[UIImage imageWithContentsOfFile:path]];
    logo.frame = CGRectMake(floor((width - 120) / 2), 18, 120, 120);
    logo.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [header addSubview:logo];

    UILabel *title = [self labelWithFrame:CGRectMake(0, 146, width, 30)
                                    font:[UIFont boldSystemFontOfSize:24]];
    title.text = @"RE-SPN";
    [header addSubview:title];

    UILabel *version = [self labelWithFrame:CGRectMake(0, 176, width, 18)
                                      font:[UIFont systemFontOfSize:13]];
    version.text = @"Version " ESPN_VERSION;
    [header addSubview:version];

    UILabel *credits = [self labelWithFrame:CGRectMake(20, 202, width - 40, 22)
                                      font:[UIFont systemFontOfSize:15]];
    credits.text = @"made with ♥ by kerthmfy";
    [header addSubview:credits];
    return header;
}

- (UILabel *)labelWithFrame:(CGRect)frame font:(UIFont *)font {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor colorWithRed:0.30 green:0.34 blue:0.42 alpha:1];   // group label color
    label.shadowColor = [UIColor whiteColor];
    label.shadowOffset = CGSizeMake(0, 1);
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return label;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section == 0) return [self headerView];
    return [super tableView:tableView viewForHeaderInSection:section];
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return (section == 0) ? 240 : [super tableView:tableView heightForHeaderInSection:section];
}

@end
