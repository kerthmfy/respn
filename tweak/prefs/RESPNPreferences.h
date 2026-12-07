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
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
@end
