// The private Preferences.framework, declared by hand: the vendored headers
// use API_AVAILABLE(), which this SDK's compiler setup rejects (checked against
// the iPhoneOS6.1 SDK). Only what these pages use is declared, and the cell
// types keep the framework's own values -- PSGroupCell is 0 and PSSwitchCell 6.
//
// Nothing here is a new class: each @interface matches the framework's, and no
// ivar of a subclass is declared anywhere in this bundle (the framework's own
// layout is not ours to guess), so a page keeps its state in the shared store or
// on the object itself.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

// The framework's own PSCellType, in its own order: a group, a row that pushes,
// a row that is checked, a plain row, and a switch. The two ends of that list
// are what these pages use; the rest are named so the numbers stay right.
typedef enum {
    RESPNGroupCell = 0,
    RESPNLinkCell,
    RESPNLinkListCell,
    RESPNListItemCell,
    RESPNTitleValueCell,
    RESPNSliderCell,
    RESPNSwitchCell,
    RESPNStaticTextCell,
    RESPNEditTextCell,
    RESPNSegmentCell,
    RESPNGiantIconCell,
    RESPNGiantCell,
    RESPNSecureEditTextCell,
    RESPNButtonCell
} RESPNCellKind;

@interface PSSpecifier : NSObject
+ (id)emptyGroupSpecifier;
+ (id)preferenceSpecifierNamed:(NSString *)name target:(id)target
                           set:(SEL)set get:(SEL)get
                        detail:(Class)detail cell:(NSInteger)cell edit:(Class)edit;
- (NSString *)name;
- (void)setProperty:(id)value forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
@end

@interface PSListController : UIViewController <UITableViewDelegate, UITableViewDataSource> {
    NSMutableArray *_specifiers;
}
- (NSArray *)specifiers;
- (void)setSpecifiers:(NSMutableArray *)specifiers;
- (PSSpecifier *)specifier;
- (void)reload;
- (void)reloadSpecifier:(PSSpecifier *)specifier;
- (PSSpecifier *)specifierAtIndex:(NSInteger)index;
@end

// iOS 6 answers specifierAtIndex: (and specifierForID:); specifierAtIndexPath:
// arrived later, and asking for one threw NSInvalidArgumentException in
// Settings, which died on the team list. Every page here is one group and then
// its rows, and a group is a section's header and footer, not a row (measured
// on the iPad on 2026-12-07: the checkmark sat one team below the favourite),
// so a row's specifier is one past its row.
static PSSpecifier *ESPNSpecifierAtRow(PSListController *controller, NSIndexPath *index) {
    NSArray *list = [controller specifiers];
    NSInteger i = (NSInteger)[index row] + 1;
    if (i < 1 || i >= (NSInteger)[list count]) return nil;
    return [list objectAtIndex:i];
}
