// Settings > RE-SPN > Favourite Teams: one row per sport RE-SPN answers, each
// pushing that sport's team list. A row says how many of its teams are followed,
// so the page is a summary as well as a way in.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "RESPNPreferences.h"
#import "ESPNStore.h"

@interface RESPNLeaguesController : PSListController
@end

@implementation RESPNLeaguesController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *list = [NSMutableArray array];

        NSInteger count = ESPNFavouriteCount();
        NSString *summary = (count == 0) ? @"No favourite teams yet."
            : [NSString stringWithFormat:@"%ld favourite team%@.", (long)count,
               (count == 1) ? @"" : @"s"];
        PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
        [group setProperty:[NSString stringWithFormat:
                           @"%@ Pick a sport, then the teams you follow. Favourites are "
                           "saved on this device; no ESPN account is needed.\n\n"
                           "NASCAR and Formula 1 are ranked by driver, which ESPN's team "
                           "list does not carry, so they are not here.", summary]
                    forKey:@"footerText"];
        [list addObject:group];

        for (NSDictionary *entry in ESPNLeagues()) {
            NSString *slug = [entry objectForKey:@"slug"];
            if (!ESPNLeaguePicksTeams(slug)) continue;
            // The label is the sport alone, never its count: the row is found
            // by that label when Settings opens a page by path, and the count
            // would make it a different row every time a team is followed.
            NSString *title = [entry objectForKey:@"title"];
            PSSpecifier *league = [PSSpecifier preferenceSpecifierNamed:title
                                                                target:self set:NULL get:NULL
                                                                detail:NSClassFromString(@"RESPNTeamsController")
                                                                  cell:RESPNLinkCell edit:NULL];
            [league setProperty:slug forKey:@"respnLeague"];
            [list addObject:league];
        }

        _specifiers = list;
    }
    return _specifiers;
}

@end
