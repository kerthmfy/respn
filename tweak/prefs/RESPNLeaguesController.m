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

        PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
        [group setProperty:@"Pick a sport, then the teams you follow. Favourites are "
                           "saved on this device; no ESPN account is needed.\n\n"
                           "NASCAR and Formula 1 are ranked by driver, which ESPN's team "
                           "list does not carry, so they are not here."
                    forKey:@"footerText"];
        [list addObject:group];

        for (NSDictionary *entry in ESPNLeagues()) {
            NSString *slug = [entry objectForKey:@"slug"];
            if (!ESPNLeaguePicksTeams(slug)) continue;
            NSString *title = [entry objectForKey:@"title"];
            NSInteger count = (NSInteger)[ESPNFavouriteTeams(slug) count];
            if (count > 0)
                title = [NSString stringWithFormat:@"%@ (%ld)", title, (long)count];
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
