// Settings > RE-SPN > Favourite Teams > <sport>: that sport's teams, each one
// checked when it is followed. Tapping a row follows or stops following it, which
// is written straight to the shared store.
//
// The page's own state (which sport, what was last read) lives in the store and
// on the object, never in an ivar: this bundle does not declare a subclass's
// ivars, because the framework's own layout is not ours to guess.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "RESPNPreferences.h"
#import "ESPNStore.h"
#import "ESPNNotify.h"

@interface RESPNTeamsController : PSListController
@end

// Associated objects, not ivars: a page's sport and its last read are kept on the
// page itself, and the framework's own ivars are left exactly as they are.
static char kRESPNTeamsLeague;
static char kRESPNTeamsLoading;

// A team list read more than ten minutes ago is read again on the next visit; a
// day's games move the list by nothing, and the college lists are 1.5 MB.
static const double kRESPNTeamsFresh = 600.0;

@implementation RESPNTeamsController

- (NSString *)league {
    NSString *slug = objc_getAssociatedObject(self, &kRESPNTeamsLeague);
    if ([slug isKindOfClass:[NSString class]]) return slug;
    slug = [[self specifier] propertyForKey:@"respnLeague"];
    if (![slug isKindOfClass:[NSString class]] || ![slug length]) return nil;
    objc_setAssociatedObject(self, &kRESPNTeamsLeague, slug,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return slug;
}

- (NSMutableArray *)rowsForTeams:(NSArray *)teams status:(NSString *)status {
    NSMutableArray *list = [NSMutableArray array];

    PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
    [group setProperty:status forKey:@"footerText"];
    [list addObject:group];

    for (NSDictionary *team in teams) {
        if (![team isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = [team objectForKey:@"name"];
        if (![name length]) continue;
        PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:name
                                                          target:self set:NULL get:NULL
                                                          detail:NULL
                                                            cell:RESPNListItemCell edit:NULL];
        [row setProperty:([team objectForKey:@"id"] ?: @"") forKey:@"respnTeam"];
        [row setProperty:([team objectForKey:@"abbreviation"] ?: @"") forKey:@"respnAbbr"];
        [list addObject:row];
    }
    return list;
}

- (NSString *)statusForTeams:(NSArray *)teams failed:(BOOL)failed {
    if ([teams count])
        return [NSString stringWithFormat:@"%lu teams. Tap one to follow it, and tap it "
                "again to stop. Favourites are saved on this device.",
                (unsigned long)[teams count]];
    if (failed) return @"ESPN's team list could not be reached. Go back and try again.";
    return @"Loading ESPN's team list…";
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSString *league = [self league];
        NSArray *teams = nil;
        if (league) teams = [ESPNCachedTeams(league) objectForKey:@"teams"];
        _specifiers = [self rowsForTeams:teams
                                  status:[self statusForTeams:teams failed:NO]];
    }
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshIfNeeded];
}

- (void)refreshIfNeeded {
    NSString *league = [self league];
    if (![league length]) return;

    NSDictionary *cache = ESPNCachedTeams(league);
    NSDate *read = [cache objectForKey:@"at"];
    double now = [NSDate timeIntervalSinceReferenceDate];
    if ([read isKindOfClass:[NSDate class]] &&
        now - [read timeIntervalSinceReferenceDate] < kRESPNTeamsFresh) return;
    if (objc_getAssociatedObject(self, &kRESPNTeamsLoading)) return;
    objc_setAssociatedObject(self, &kRESPNTeamsLoading,
                             [NSNumber numberWithBool:YES],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Off the main thread: the settings list is on screen while this runs, and
    // the college lists take a second or two.
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *read = nil;
        NSURL *url = ESPNTeamsAPIURL(league);
        if (url) {
            NSMutableURLRequest *request =
                [NSMutableURLRequest requestWithURL:url
                                        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                    timeoutInterval:20.0];
            [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
            [request setValue:kESPNFeedUserAgent forHTTPHeaderField:@"User-Agent"];
            NSHTTPURLResponse *response = nil;
            NSError *error = nil;
            NSData *json = [NSURLConnection sendSynchronousRequest:request
                                                  returningResponse:&response
                                                              error:&error];
            if ([response isKindOfClass:[NSHTTPURLResponse class]] &&
                [(NSHTTPURLResponse *)response statusCode] >= 400) json = nil;
            if ([json length]) read = ESPNTeamsInPayload(json);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            objc_setAssociatedObject(self, &kRESPNTeamsLoading, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSArray *teams = read;
            if ([teams count]) ESPNCacheTeams(league, teams);
            else teams = [ESPNCachedTeams(league) objectForKey:@"teams"];
            [self setSpecifiers:[self rowsForTeams:teams
                                            status:[self statusForTeams:teams
                                                                 failed:([teams count] == 0)]]];
            [self reload];
        });
    });
}

- (NSString *)teamOfRow:(PSSpecifier *)row {
    NSString *teamId = [row propertyForKey:@"respnTeam"];
    return [teamId isKindOfClass:[NSString class]] ? teamId : nil;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)index {
    UITableViewCell *cell = [super tableView:table cellForRowAtIndexPath:index];
    PSSpecifier *row = [self specifierAtIndexPath:index];
    NSString *teamId = [self teamOfRow:row];
    NSString *league = [self league];
    BOOL followed = ([teamId length] && [league length] &&
                     ESPNFavouriteContains(league, teamId));
    [cell setAccessoryType:(followed ? UITableViewCellAccessoryCheckmark
                                     : UITableViewCellAccessoryNone)];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)index {
    [table deselectRowAtIndexPath:index animated:YES];
    PSSpecifier *row = [self specifierAtIndexPath:index];
    NSString *teamId = [self teamOfRow:row];
    NSString *league = [self league];
    if (![teamId length] || ![league length]) return;
    NSString *abbr = [row propertyForKey:@"respnAbbr"];
    if (![abbr isKindOfClass:[NSString class]]) abbr = nil;
    ESPNFavouriteToggle(league, teamId, abbr, [row name]);
    [table reloadRowsAtIndexPaths:[NSArray arrayWithObject:index]
                 withRowAnimation:UITableViewRowAnimationNone];
}

@end
