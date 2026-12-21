// Settings > RE-SPN: one list of choices, read from the specifier that pushed
// it. Two pages use it -- the board the iPad opens on, and how often the alerts
// are checked -- and both are written straight to the shared store.
//
// The choices are read from the store each time the page is shown, never kept:
// the store is the one place either app reads them from.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "RESPNPreferences.h"
#import "ESPNStore.h"

@interface RESPNPickController : PSListController
@end

@implementation RESPNPickController

// What this page is choosing, set by the row that pushed it.
- (NSString *)choiceKey {
    NSString *key = [[self specifier] propertyForKey:@"respnKey"];
    return [key isKindOfClass:[NSString class]] ? key : nil;
}

- (NSString *)titleForSeconds:(double)seconds {
    if (seconds < 60.0) return [NSString stringWithFormat:@"%.0f seconds", seconds];
    if (seconds < 120.0) return @"1 minute";
    return [NSString stringWithFormat:@"%.0f minutes", seconds / 60.0];
}

- (NSArray *)choices {   // each {value, title}
    NSString *key = [self choiceKey];
    NSMutableArray *out = [NSMutableArray array];
    if ([key isEqualToString:@"checkInterval"]) {
        for (NSNumber *seconds in ESPNCheckIntervalChoices()) {
            if (![seconds isKindOfClass:[NSNumber class]]) continue;
            [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                            [NSString stringWithFormat:@"%.0f", [seconds doubleValue]], @"value",
                            [self titleForSeconds:[seconds doubleValue]], @"title",
                            nil]];
        }
    } else if ([key isEqualToString:@"dayFollow"]) {
        for (NSDictionary *entry in ESPNDayFollowChoices()) {
            NSString *value = [entry objectForKey:@"value"];
            NSString *title = [entry objectForKey:@"title"];
            if (![value length] || ![title length]) continue;
            [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                            value, @"value", title, @"title", nil]];
        }
    } else if ([key isEqualToString:@"defaultSport"]) {
        for (NSDictionary *entry in ESPNLeagues()) {
            NSString *slug = [entry objectForKey:@"slug"];
            NSString *title = [entry objectForKey:@"title"];
            if (![slug length] || ![title length]) continue;
            [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                            slug, @"value", title, @"title", nil]];
        }
    }
    return out;
}

- (NSString *)chosen {
    if ([[self choiceKey] isEqualToString:@"checkInterval"])
        return [NSString stringWithFormat:@"%.0f", ESPNCheckInterval()];
    if ([[self choiceKey] isEqualToString:@"dayFollow"])
        return ESPNDayFollow();
    return ESPNDefaultSport();
}

- (void)choose:(NSString *)value {
    if (![value isKindOfClass:[NSString class]] || ![value length]) return;
    if ([[self choiceKey] isEqualToString:@"checkInterval"])
        ESPNSetCheckInterval([value doubleValue]);
    else if ([[self choiceKey] isEqualToString:@"dayFollow"])
        ESPNSetDayFollow(value);
    else
        ESPNSetDefaultSport(value);
}

- (NSString *)footerText {
    if ([[self choiceKey] isEqualToString:@"dayFollow"])
        return @"Which day the date strip follows. ESPN's day is a US day, so east "
                "of UTC its games fall on the day after the label and a day tapped "
                "is asked a day late. This device's day asks one day further back, "
                "so a label's games are those played on that day where the phone is.";
    if ([[self choiceKey] isEqualToString:@"checkInterval"])
        return @"How often RE-SPN checks ESPN while ScoreCenter is open. A game in "
                "progress is checked more than once, so its final score is seen soon "
                "after it ends.";
    return @"The iPad opens on this board. Its drawer lists MLB, NFL, NBA, NHL, PGA "
            "and NASCAR; a sport it does not list opens the NBA board.";
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *list = [NSMutableArray array];
        PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
        [group setProperty:[self footerText] forKey:@"footerText"];
        [list addObject:group];

        for (NSDictionary *choice in [self choices]) {
            PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:[choice objectForKey:@"title"]
                                                              target:self set:NULL get:NULL
                                                              detail:NULL
                                                                cell:RESPNListItemCell edit:NULL];
            [row setProperty:[choice objectForKey:@"value"] forKey:@"respnValue"];
            [list addObject:row];
        }
        _specifiers = list;
    }
    return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)index {
    UITableViewCell *cell = [super tableView:table cellForRowAtIndexPath:index];
    NSString *value = [ESPNSpecifierAtRow(self, index) propertyForKey:@"respnValue"];
    BOOL chosen = ([value isKindOfClass:[NSString class]] &&
                   [value isEqualToString:[self chosen]]);
    [cell setAccessoryType:(chosen ? UITableViewCellAccessoryCheckmark
                                   : UITableViewCellAccessoryNone)];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)index {
    [table deselectRowAtIndexPath:index animated:YES];
    NSString *value = [ESPNSpecifierAtRow(self, index) propertyForKey:@"respnValue"];
    if (![value isKindOfClass:[NSString class]] || ![value length]) return;
    [self choose:value];
    [self reload];
}

@end
