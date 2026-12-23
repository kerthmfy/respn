// ESPNRemote -- drive ScoreCenter from the shell, from inside the app.
//
// The device's HID touch injector cannot work here: /usr/bin/stouch is a 2018
// build that needs IOHIDEventSystemClientCreateWithType (iOS 9+), and hand-made
// IOHID digitizer events dispatched from a root CLI are ignored on this 6.1.3
// stack. So this does not synthesize touches at all -- it runs inside the app,
// where the objects are reachable, and calls them.
//
// Protocol: commands, one per line, in the app's own Documents folder
//
//   /var/mobile/Applications/<UUID>/Documents/espn-cmd.txt
//
// (the app is sandboxed and cannot read /var/mobile/Library). The file is
// consumed and answered in Documents/espn-cmd.out. Everything runs on the main
// queue every 0.5 s, so the app stays in charge of its own state.
//
//   dump                 view tree: class, frame, label text, table section count
//   vc                   view controllers, including drawer-container ivars
//   tabs                 tab bar buttons and which one is selected
//   tab N                select tab bar button N
//   text NEEDLE          views whose text contains NEEDLE, with tap points
//   press NEEDLE         activate the control/cell around the first text match
//   tables               visible UITableViews: index, sections, rows per section
//   row T S R            select row R of section S in table T
//   menu [show|hide]      the drawer container's own menu, open or closed
//   menurow NAME          select the drawer's own row that shows NAME
//
// The Settings app is driven the same way: its RE-SPN page is the page's own
// controller, and its rows are selected through the page's own delegate.
//
//   page                   push RE-SPN onto Settings' navigation stack
//   cells                  the visible table's cells: label, and checkmark
//   cellrow T S R          select row R of section S in table T
//   segment NAME           select the board's own tab, by its title
//   panel NAME             scroll the board's strip to the panel headed NAME
//   dates                  the date strip's labels, and which one is lit
//   tap X Y              hit-test the window at a point (points, not pixels)
//   back                 pop the top navigation controller
//   shot                 render the window to Documents/espn-shot.png
//
// The favourites and the alerts are the store's own, so these read and write it
// through the tweak's own functions, on the app's own main queue:
//
//   store                favourites, switches, interval, default sport, files
//   fav                  the favourites the store holds
//   fav S T              toggle team T of league S (the Settings page's call)
//   teams S              the team list the store has cached for a league
//   notices              queued starts, finals already seen, iOS's queue
//   tick                 run the notifier's check now
//   testnotice           ask for a test notice, then run the check
//
// The window is 320x480 points on a 4S, i.e. half the screenshot's pixels.

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <dlfcn.h>

// The store's own functions live in the app's tweak dylib, not in this one:
// they are looked up by name when a command runs. Linking them would leave the
// dylib with symbols dyld cannot bind on iOS 6, and MobileSubstrate would not
// load it at all (measured on both devices on 2026-12-07: no marker, no ticker).
typedef NSDictionary *(*FavouritesFn)(void);
typedef BOOL (*ContainsFn)(NSString *, NSString *);
typedef void (*ToggleFn)(NSString *, NSString *, NSString *, NSString *);
typedef NSArray *(*TeamsFn)(NSString *);
typedef NSArray *(*LeaguesFn)(void);
typedef NSInteger (*CountFn)(void);
typedef BOOL (*BoolFn)(void);
typedef void (*SetBoolFn)(BOOL);
typedef double (*IntervalFn)(void);
typedef NSString *(*StringFn)(void);
typedef NSDictionary *(*CachedTeamsFn)(NSString *);
typedef NSDictionary *(*DictionaryFn)(void);

// The drawer is the app's own sliding menu, and this is its own menu API.
@protocol ESPNDrawerMenu <NSObject>
- (void)showMenu;
- (void)hideMenu;
- (void)toggleMenu;
- (BOOL)isMenuShowing;
@end

static NSString *DocsPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
}
static NSString *CmdPath(void)  { return [DocsPath() stringByAppendingPathComponent:@"espn-cmd.txt"]; }
static NSString *OutPath(void)  { return [DocsPath() stringByAppendingPathComponent:@"espn-cmd.out"]; }
static NSString *ShotPath(void) { return [DocsPath() stringByAppendingPathComponent:@"espn-shot.png"]; }

// ScoreCenter shows the macro (game detail) in its own window, so the *key*
// window is the only reliable answer to "what is on screen" -- picking the
// first normal-level window reports the scoreboard while the detail is visible.
static UIWindow *KeyWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *key = [app keyWindow];
    if (key) return key;
    for (UIWindow *w in [app windows]) {
        if (w.windowLevel == UIWindowLevelNormal) return w;
    }
    return nil;
}

static void Append(NSMutableString *out, NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    [out appendString:s];
    [out appendString:@"\n"];
}

// The text a view is showing, whether it is a label, a button or a text field.
static NSString *ViewText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return [(UILabel *)v text];
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [[(UIButton *)v titleLabel] text];
        if ([t length]) return t;
        return [[(UIButton *)v currentTitle] length] ? [(UIButton *)v currentTitle] : nil;
    }
    if ([v isKindOfClass:[UITextField class]]) return [(UITextField *)v text];
    if ([v isKindOfClass:[UINavigationBar class]]) return [(UINavigationBar *)v topItem].title;
    return nil;
}

// Path from a window down to the point, so a view's location on screen is the
// sum of the frames of its ancestors.
static CGPoint ScreenOrigin(UIView *v) {
    CGPoint p = CGPointZero;
    UIView *cur = v;
    while (cur) {
        p.x += [cur frame].origin.x;
        p.y += [cur frame].origin.y;
        cur = [cur superview];
    }
    return p;
}

static void DumpView(UIView *v, int depth, NSMutableString *out) {
    NSMutableString *pad = [NSMutableString string];
    for (int i = 0; i < depth; i++) [pad appendString:@"  "];
    CGRect f = [v frame];
    NSString *text = ViewText(v);
    NSString *extra = @"";
    if ([text length]) extra = [NSString stringWithFormat:@" text=\"%@\"", text];
    if ([v isKindOfClass:[UITableView class]])
        extra = [extra stringByAppendingFormat:@" sections=%d", (int)[(UITableView *)v numberOfSections]];
    Append(out, @"%@%@ (%.0f,%.0f %.0fx%.0f)%@", pad, NSStringFromClass([v class]),
           f.origin.x, f.origin.y, f.size.width, f.size.height, extra);
    for (UIView *sub in [v subviews]) DumpView(sub, depth + 1, out);
}

static void CollectTables(UIView *v, NSMutableArray *into) {
    if ([v isKindOfClass:[UITableView class]] && ![v isHidden] && [v alpha] > 0.01)
        [into addObject:v];
    for (UIView *sub in [v subviews]) CollectTables(sub, into);
}

static UIView *FindByText(UIView *root, NSString *needle) {
    NSString *text = ViewText(root);
    if ([text length] && [text rangeOfString:needle
                                     options:NSCaseInsensitiveSearch].location != NSNotFound)
        return root;
    for (UIView *sub in [root subviews]) {
        UIView *hit = FindByText(sub, needle);
        if (hit) return hit;
    }
    return nil;
}

static void ListByText(UIView *root, NSString *needle, NSMutableString *out) {
    NSString *text = ViewText(root);
    if ([text length] && [text rangeOfString:needle
                                     options:NSCaseInsensitiveSearch].location != NSNotFound) {
        CGPoint o = ScreenOrigin(root);
        CGRect f = [root frame];
        Append(out, @"  %@ \"%@\" at (%.0f,%.0f) %.0fx%.0f", NSStringFromClass([root class]),
               text, o.x, o.y, f.size.width, f.size.height);
    }
    for (UIView *sub in [root subviews]) ListByText(sub, needle, out);
}

// Activate whatever the view is: a control, a cell, or a tab button.
static BOOL ActivateView(UIView *v, NSMutableString *out) {
    UIView *cur = v;
    while (cur) {
        if ([cur isKindOfClass:[UITableViewCell class]]) {
            UIView *p = [cur superview];
            while (p && ![p isKindOfClass:[UITableView class]]) p = [p superview];
            if (p) {
                UITableView *table = (UITableView *)p;
                NSIndexPath *ip = [table indexPathForCell:(UITableViewCell *)cur];
                Append(out, @"select cell %@ (%d,%d)", ip, (int)[ip section], (int)[ip row]);
                id<UITableViewDelegate> d = [table delegate];
                if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
                    [d tableView:table didSelectRowAtIndexPath:ip];
                [table deselectRowAtIndexPath:ip animated:YES];
                return YES;
            }
        }
        if ([cur isKindOfClass:[UIControl class]]) {
            Append(out, @"press %@", NSStringFromClass([cur class]));
            [(UIControl *)cur sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
        cur = [cur superview];
    }
    return NO;
}

// ScoreCenter's game cards are not controls: they take taps through a
// UITapGestureRecognizer on an ancestor view, so a hit test that only looks for
// UIControl/UITableViewCell does nothing there. Fire the recognizer's own
// target/action pairs instead of inventing a touch.
static id IvarValue(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable([obj class], name);
    if (!iv) return nil;
    @try { return object_getIvar(obj, iv); } @catch (NSException *e) { return nil; }
}

static SEL IvarSelector(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable([obj class], name);
    if (!iv) return NULL;
    void *addr = (__bridge void *)obj;
    SEL sel = NULL;
    memcpy(&sel, (char *)addr + ivar_getOffset(iv), sizeof(SEL));
    return sel;
}

static BOOL FireTapGesture(UIView *v, NSMutableString *out) {
    UIView *cur = v;
    while (cur) {
        for (UIGestureRecognizer *g in [cur gestureRecognizers]) {
            if (![g isKindOfClass:[UITapGestureRecognizer class]]) continue;
            if ([g state] != UIGestureRecognizerStatePossible) continue;
            NSArray *targets = nil;
            @try { targets = IvarValue(g, "_targets"); } @catch (NSException *e) { targets = nil; }
            for (id t in targets) {
                id target = IvarValue(t, "_target");
                SEL action = IvarSelector(t, "_action");
                if (!target || !action) continue;
                if (![target respondsToSelector:action]) continue;
                Append(out, @"firing %@ on %@ (gesture on %@)", NSStringFromSelector(action),
                       NSStringFromClass([target class]), NSStringFromClass([cur class]));
                typedef void (*ActionFn)(id, SEL, id);
                ((ActionFn)[target methodForSelector:action])(target, action, g);
                return YES;
            }
        }
        cur = [cur superview];
    }
    return NO;
}

// A drawer container keeps its children in ivars, not in childViewControllers.
static void DumpChildVCs(UIViewController *vc, int depth, NSMutableString *out) {
    NSMutableString *pad = [NSMutableString string];
    for (int i = 0; i < depth; i++) [pad appendString:@"  "];
    Append(out, @"%@%@", pad, NSStringFromClass([vc class]));
    for (UIViewController *child in [vc childViewControllers]) DumpChildVCs(child, depth + 1, out);
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *top = [(UINavigationController *)vc topViewController];
        Append(out, @"%@  top: %@", pad, NSStringFromClass([top class]));
        DumpChildVCs(top, depth + 1, out);
    }
    if ([vc presentedViewController]) DumpChildVCs([vc presentedViewController], depth + 1, out);

    Class klass = [vc class];
    while (klass && klass != [NSObject class]) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(klass, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *enc = ivar_getTypeEncoding(ivars[i]);
            if (!enc || enc[0] != '@') continue;
            id value = nil;
            @try { value = object_getIvar(vc, ivars[i]); } @catch (NSException *e) { continue; }
            if ([value isKindOfClass:[UIViewController class]])
                Append(out, @"%@  ivar %s = %@", pad, ivar_getName(ivars[i]),
                       NSStringFromClass([value class]));
            else if ([value isKindOfClass:[NSArray class]])
                Append(out, @"%@  ivar %s = NSArray(%lu)", pad, ivar_getName(ivars[i]),
                       (unsigned long)[value count]);
        }
        if (ivars) free(ivars);
        klass = class_getSuperclass(klass);
    }
}

static UITabBar *FindTabBarView(UIView *v) {
    if ([v isKindOfClass:[UITabBar class]] && ![v isHidden]) return (UITabBar *)v;
    for (UIView *sub in [v subviews]) {
        UITabBar *hit = FindTabBarView(sub);
        if (hit) return hit;
    }
    return nil;
}

// The card grid is the table whose delegate is the scoreboard panel, not the
// drawer menu's table (which is the other visible one).
static UITableView *FindCardTable(UIView *root, NSMutableString *out) {
    NSMutableArray *tables = [NSMutableArray array];
    CollectTables(root, tables);
    UITableView *fallback = nil;
    for (UITableView *t in tables) {
        NSString *d = NSStringFromClass([[t delegate] class]);
        if ([d rangeOfString:@"Panel" options:NSCaseInsensitiveSearch].location != NSNotFound)
            return t;
        BOOL isMenu = ([d rangeOfString:@"Menu" options:NSCaseInsensitiveSearch].location != NSNotFound);
        if (!fallback && !isMenu) fallback = t;
    }
    if (out) Append(out, @"(no Panel delegate; using %@)",
                    fallback ? NSStringFromClass([[fallback delegate] class]) : @"nothing");
    return fallback;
}

// A game card is an ESPNSCMicroView inside an ESPNSCEventsCell. The real touch
// path is: cell touchesEnded: -> cell.delegate (ESPNSCEventsViewController)
// -> eventsCell:didSelectEvent:. Neither a UITableView row selection nor a
// control press reaches it, so the card's own event object is handed over.
static void CollectMicroViews(UIView *v, NSMutableArray *into) {
    Class micro = NSClassFromString(@"ESPNSCMicroView");
    if (micro && [v isKindOfClass:micro] && ![v isHidden]) [into addObject:v];
    for (UIView *sub in [v subviews]) CollectMicroViews(sub, into);
}

static NSString *EventLabel(id event) {
    if (!event) return @"nil";
    for (NSString *key in [NSArray arrayWithObjects:@"eventUid", @"uid", @"eventId", nil]) {
        @try {
            id value = [event valueForKey:key];
            if (value) return [NSString stringWithFormat:@"%@=%@", key, value];
        } @catch (NSException *e) { }
    }
    return [event description];
}

static NSArray *TabButtons(UITabBar *bar) {
    NSMutableArray *buttons = [NSMutableArray array];
    for (UIView *v in [bar subviews]) {
        if ([v isKindOfClass:NSClassFromString(@"UITabBarButton")]) [buttons addObject:v];
    }
    return buttons;
}

static void RenderShot(NSMutableString *out) {
    UIWindow *w = KeyWindow();
    if (!w) { Append(out, @"no window"); return; }
    UIGraphicsBeginImageContextWithOptions([w bounds].size, YES, 2.0);
    [[w layer] renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    BOOL ok = [UIImagePNGRepresentation(img) writeToFile:ShotPath() atomically:YES];
    Append(out, @"shot %@ -> %@", ok ? @"ok" : @"failed", ShotPath());
}

static void RunCommand(NSString *line, NSMutableString *out) {
    NSArray *parts = [line componentsSeparatedByString:@" "];
    if ([parts count] == 0) return;
    NSString *cmd = [parts objectAtIndex:0];
    UIWindow *w = KeyWindow();

    if ([cmd isEqualToString:@"dump"]) {
        if (!w) { Append(out, @"no window"); return; }
        DumpView(w, 0, out);
        return;
    }
    if ([cmd isEqualToString:@"vc"]) {
        UIViewController *root = [w rootViewController];
        if (!root) { Append(out, @"no root view controller"); return; }
        DumpChildVCs(root, 0, out);
        return;
    }
    if ([cmd isEqualToString:@"tabs"]) {
        UITabBar *bar = w ? FindTabBarView(w) : nil;
        if (!bar) { Append(out, @"no tab bar"); return; }
        id delegate = [bar delegate];
        Append(out, @"bar delegate=%@", delegate ? NSStringFromClass([delegate class]) : @"nil");
        NSArray *buttons = TabButtons(bar);
        for (NSUInteger i = 0; i < [buttons count]; i++) {
            UIView *b = [buttons objectAtIndex:i];
            NSString *title = nil;
            for (UIView *sub in [b subviews]) {
                NSString *t = ViewText(sub);
                if ([t length]) { title = t; break; }
            }
            Append(out, @"  [%lu] %@ selected=%d", (unsigned long)i, title ?: @"?",
                   (int)[(UIControl *)b isSelected]);
        }
        return;
    }
    if ([cmd isEqualToString:@"tab"] && [parts count] >= 2) {
        UITabBar *bar = w ? FindTabBarView(w) : nil;
        if (!bar) { Append(out, @"no tab bar"); return; }
        NSArray *buttons = TabButtons(bar);
        NSInteger n = [[parts objectAtIndex:1] integerValue];
        if (n < 0 || n >= (NSInteger)[buttons count]) { Append(out, @"tab out of range"); return; }
        NSArray *items = [bar items];
        id delegate = [bar delegate];
        Append(out, @"tab %d: bar=%@ items=%lu delegate=%@", (int)n,
               NSStringFromClass([bar class]), (unsigned long)[items count],
               delegate ? NSStringFromClass([delegate class]) : @"nil");
        if (n < (NSInteger)[items count]) {
            UITabBarItem *item = [items objectAtIndex:n];
            // ScoreCenter's own controller is the bar delegate; tapping a tab
            // button ends up in exactly this callback, so call it directly.
            if ([delegate respondsToSelector:@selector(tabBar:didSelectItem:)]) {
                [delegate tabBar:bar didSelectItem:item];
                Append(out, @"called tabBar:didSelectItem:");
            } else {
                Append(out, @"delegate does not implement tabBar:didSelectItem:");
            }
        }
        UIControl *b = [buttons objectAtIndex:n];
        [bar setSelectedItem:[items objectAtIndex:n]];
        [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        return;
    }
    if ([cmd isEqualToString:@"text"] && [parts count] >= 2) {
        if (!w) { Append(out, @"no window"); return; }
        NSString *needle = [line substringFromIndex:[@"text " length]];
        Append(out, @"matching \"%@\":", needle);
        ListByText(w, needle, out);
        return;
    }
    if ([cmd isEqualToString:@"press"] && [parts count] >= 2) {
        if (!w) { Append(out, @"no window"); return; }
        NSString *needle = [line substringFromIndex:[@"press " length]];
        UIView *hit = FindByText(w, needle);
        if (!hit) { Append(out, @"nothing showing \"%@\"", needle); return; }
        Append(out, @"found %@ \"%@\"", NSStringFromClass([hit class]), ViewText(hit));
        if (!ActivateView(hit, out) && !FireTapGesture(hit, out))
            Append(out, @"nothing activatable around it");
        return;
    }
    if ([cmd isEqualToString:@"tables"]) {
        NSMutableArray *tables = [NSMutableArray array];
        if (w) CollectTables(w, tables);
        Append(out, @"%lu tables", (unsigned long)[tables count]);
        for (NSUInteger i = 0; i < [tables count]; i++) {
            UITableView *t = [tables objectAtIndex:i];
            NSMutableString *shape = [NSMutableString string];
            for (NSInteger s = 0; s < (NSInteger)[t numberOfSections]; s++)
                [shape appendFormat:@"%d ", (int)[t numberOfRowsInSection:s]];
            Append(out, @"  [%lu] %@ sections=%d rows=%@ delegate=%@", (unsigned long)i,
                   NSStringFromClass([t class]), (int)[t numberOfSections], shape,
                   NSStringFromClass([[t delegate] class]));
        }
        return;
    }
    // A game card is a row in the scoreboard panel's table; selecting it is what
    // the app itself does, and it pushes ESPNSCMacroViewController.
    if ([cmd isEqualToString:@"games"]) {
        if (!w) { Append(out, @"no window"); return; }
        UITableView *t = FindCardTable(w, out);
        if (!t) { Append(out, @"no card table"); return; }
        Append(out, @"cards: %@ sections=%d rows=%d delegate=%@",
               NSStringFromClass([t class]), (int)[t numberOfSections],
               (int)[t numberOfRowsInSection:0], NSStringFromClass([[t delegate] class]));
        for (NSInteger r = 0; r < (NSInteger)[t numberOfRowsInSection:0]; r++) {
            UITableViewCell *cell = [t cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
            Append(out, @"  row %d: %@", (int)r, cell ? NSStringFromClass([cell class]) : @"(not loaded)");
        }
        return;
    }
    if ([cmd isEqualToString:@"cards"]) {
        if (!w) { Append(out, @"no window"); return; }
        NSMutableArray *micros = [NSMutableArray array];
        CollectMicroViews(w, micros);
        Append(out, @"%lu cards on screen", (unsigned long)[micros count]);
        for (NSUInteger i = 0; i < [micros count]; i++) {
            UIView *m = [micros objectAtIndex:i];
            id event = nil;
            @try { event = [m valueForKey:@"event"]; } @catch (NSException *e) { }
            CGPoint o = ScreenOrigin(m);
            Append(out, @"  card %lu at (%.0f,%.0f) %.0fx%.0f event=%@", (unsigned long)i,
                   o.x, o.y, [m frame].size.width, [m frame].size.height, EventLabel(event));
        }
        return;
    }
    if ([cmd isEqualToString:@"card"] && [parts count] >= 2) {
        if (!w) { Append(out, @"no window"); return; }
        NSMutableArray *micros = [NSMutableArray array];
        CollectMicroViews(w, micros);
        NSInteger n = [[parts objectAtIndex:1] integerValue];
        if (n < 0 || n >= (NSInteger)[micros count]) {
            Append(out, @"card %d out of range (0..%d)", (int)n, (int)[micros count] - 1);
            return;
        }
        UIView *micro = [micros objectAtIndex:n];
        id event = nil;
        @try { event = [micro valueForKey:@"event"]; } @catch (NSException *e) { }
        UIView *cellView = [micro superview];
        while (cellView && ![cellView isKindOfClass:[UITableViewCell class]])
            cellView = [cellView superview];
        if (!cellView) { Append(out, @"card has no cell ancestor"); return; }
        id delegate = nil;
        @try { delegate = [cellView valueForKey:@"delegate"]; } @catch (NSException *e) { }
        if (!delegate) { Append(out, @"cell has no delegate"); return; }
        Append(out, @"opening card %d (%@) via %@", (int)n, EventLabel(event),
               NSStringFromClass([delegate class]));
        SEL open = NSSelectorFromString(@"eventsCell:didSelectEvent:");
        if ([delegate respondsToSelector:open]) {
            typedef void (*OpenFn)(id, SEL, id, id);
            ((OpenFn)[delegate methodForSelector:open])(delegate, open, cellView, event);
            Append(out, @"called eventsCell:didSelectEvent:");
        } else {
            Append(out, @"delegate does not implement eventsCell:didSelectEvent:");
        }
        return;
    }
    if ([cmd isEqualToString:@"game"] && [parts count] >= 2) {
        if (!w) { Append(out, @"no window"); return; }
        UITableView *t = FindCardTable(w, out);
        if (!t) { Append(out, @"no card table"); return; }
        NSInteger r = [[parts objectAtIndex:1] integerValue];
        if (r < 0 || r >= (NSInteger)[t numberOfRowsInSection:0]) {
            Append(out, @"row %d out of range (0..%d)", (int)r,
                   (int)[t numberOfRowsInSection:0] - 1);
            return;
        }
        NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:0];
        Append(out, @"opening card row %d via %@", (int)r,
               NSStringFromClass([[t delegate] class]));
        id<UITableViewDelegate> d = [t delegate];
        if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
            [d tableView:t didSelectRowAtIndexPath:ip];
        else
            Append(out, @"delegate has no didSelectRow");
        return;
    }
    if ([cmd isEqualToString:@"row"] && [parts count] >= 4) {
        NSMutableArray *tables = [NSMutableArray array];
        if (w) CollectTables(w, tables);
        NSInteger ti = [[parts objectAtIndex:1] integerValue];
        NSInteger s  = [[parts objectAtIndex:2] integerValue];
        NSInteger r  = [[parts objectAtIndex:3] integerValue];
        if (ti < 0 || ti >= (NSInteger)[tables count]) { Append(out, @"no such table"); return; }
        UITableView *t = [tables objectAtIndex:ti];
        if (r < 0 || r >= (NSInteger)[t numberOfRowsInSection:s]) { Append(out, @"row out of range"); return; }
        NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:s];
        Append(out, @"selecting %@ in %@", ip, NSStringFromClass([t class]));
        id<UITableViewDelegate> d = [t delegate];
        if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
            [d tableView:t didSelectRowAtIndexPath:ip];
        return;
    }
    if ([cmd isEqualToString:@"tap"] && [parts count] >= 3) {
        if (!w) { Append(out, @"no window"); return; }
        CGPoint p = CGPointMake([[parts objectAtIndex:1] floatValue],
                                [[parts objectAtIndex:2] floatValue]);
        UIView *hit = [w hitTest:p withEvent:nil];
        // Which day's label is under the point: the tap's own hit is a cell's
        // content view, and the day is the text of its cell.
        NSString *under = nil;
        for (UIView *v = hit; v && !under; v = [v superview]) {
            if ([v isKindOfClass:[UITableViewCell class]]) under = [[(UITableViewCell *)v textLabel] text];
            for (UIView *sub in [v subviews])
                if (!under) under = ViewText(sub);
        }
        Append(out, @"hit %@ at %.0f,%.0f text \"%@\"", hit ? NSStringFromClass([hit class]) : @"nil",
               p.x, p.y, under ?: @"");

        if (hit && !ActivateView(hit, out)) {
            // The date strip is a grid of its own cells: a tap selects the
            // day's cell through the table's delegate.
            UITableView *table = nil;
            UIView *cell = nil;
            for (UIView *v = hit; v && !table; v = [v superview]) {
                if ([v isKindOfClass:[UITableViewCell class]] && !cell) cell = v;
                if ([v isKindOfClass:[UITableView class]]) table = (UITableView *)v;
            }
            if (table && cell) {
                NSIndexPath *ip = [table indexPathForCell:(UITableViewCell *)cell];
                id<UITableViewDelegate> d = [table delegate];
                Append(out, @"tap cell %@", ip);
                if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
                    [d tableView:table didSelectRowAtIndexPath:ip];
            } else if (!FireTapGesture(hit, out)) {
                Append(out, @"nothing activatable there");
            }
        }
        return;
    }
    if ([cmd isEqualToString:@"menu"]) {
        // The drawer is a sliding menu (ETRSlidingMenuViewController on the
        // iPad, ESPNSCSlidingMenuViewController on the phone), and its own
        // showMenu / hideMenu is the same call the hamburger button makes.
        UIViewController *container = nil;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:[w rootViewController]];
        while ([stack count] && !container) {
            UIViewController *vc = [stack lastObject];
            [stack removeLastObject];
            if (![vc isKindOfClass:[UIViewController class]]) continue;
            if ([vc respondsToSelector:@selector(toggleMenu)] &&
                [vc respondsToSelector:@selector(showMenu)]) { container = vc; break; }
            // The container is the one class the app names, so the loop looks
            // for its own menu methods, not for a class name.
            [stack addObjectsFromArray:[vc childViewControllers]];
            if ([vc presentedViewController]) [stack addObject:[vc presentedViewController]];
        }
        if (!container) { Append(out, @"no drawer container"); return; }
        NSString *what = [parts count] >= 2 ? [parts objectAtIndex:1] : @"toggle";
        id<ESPNDrawerMenu> menu = (id<ESPNDrawerMenu>)container;
        if ([what isEqualToString:@"show"]) [menu showMenu];
        else if ([what isEqualToString:@"hide"]) [menu hideMenu];
        else [menu toggleMenu];
        Append(out, @"menu %@ showing=%d", what, (int)[menu isMenuShowing]);
        return;
    }
    if ([cmd isEqualToString:@"menurow"] && [parts count] >= 2) {
        // Selecting by index is fragile: the same view moves to a submenu (its
        // own "More Sports") and back, so the row is found by the text the
        // app's own cell shows, and selected through the delegate.
        NSString *(^label)(NSIndexPath *) = ^NSString *(NSIndexPath *ip) {
            NSMutableArray *tables = [NSMutableArray array];
            if (w) CollectTables(w, tables);
            for (UITableView *table in tables) {
                if ([table numberOfSections] != 2) continue;
                if (ip.section >= (NSInteger)[table numberOfSections]) continue;
                if (ip.row >= (NSInteger)[table numberOfRowsInSection:ip.section]) continue;
                id<UITableViewDataSource> source = [table dataSource];
                if (![source respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)])
                    continue;
                UITableViewCell *cell = [source tableView:table cellForRowAtIndexPath:ip];
                NSString *text = [[cell textLabel] text];
                if ([text length]) return text;
            }
            return nil;
        };
        NSString *needle = [[line substringFromIndex:[@"menurow " length]]
                             stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray *tables = [NSMutableArray array];
        if (w) CollectTables(w, tables);
        for (UITableView *table in tables) {
            if ([table numberOfSections] != 2) continue;
            for (NSInteger section = 0; section < 2; section++) {
                for (NSInteger row = 0; row < (NSInteger)[table numberOfRowsInSection:section]; row++) {
                    NSIndexPath *ip = [NSIndexPath indexPathForRow:row inSection:section];
                    NSString *text = label(ip);
                    if (![text length]) continue;
                    if ([text caseInsensitiveCompare:needle] != NSOrderedSame) continue;
                    Append(out, @"row %@ shows \"%@\"", ip, text);
                    id<UITableViewDelegate> d = [table delegate];
                    if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
                        [d tableView:table didSelectRowAtIndexPath:ip];
                    return;
                }
            }
        }
        Append(out, @"no row shows \"%@\"", needle);
        return;
    }
    if ([cmd isEqualToString:@"page"]) {
        // The prefs bundle is loaded by PreferenceLoader when its row is tapped,
        // so it is loaded here first, as that tap would.
        NSBundle *bundle = [NSBundle bundleWithPath:
                            @"/Library/PreferenceBundles/RESPNPrefs.bundle"];
        if (bundle && ![bundle isLoaded]) [bundle load];
        Class page = NSClassFromString(@"RESPNListController");
        if (!page) { Append(out, @"no RE-SPN page in this app"); return; }
        UIViewController *root = [w rootViewController];
        UINavigationController *nav = nil;
        for (UIViewController *vc = root; vc && !nav; vc = [vc presentedViewController])
            if ([vc isKindOfClass:[UINavigationController class]]) nav = (UINavigationController *)vc;
        if (!nav && [root isKindOfClass:[UINavigationController class]])
            nav = (UINavigationController *)root;
        if (!nav) { Append(out, @"no navigation controller"); return; }
        UIViewController *pushed = [[page alloc] init];
        [nav pushViewController:pushed animated:NO];
        Append(out, @"pushed %@", NSStringFromClass([pushed class]));
        return;
    }
    if ([cmd isEqualToString:@"cells"]) {
        NSMutableArray *tables = [NSMutableArray array];
        if (w) CollectTables(w, tables);
        for (NSUInteger t = 0; t < [tables count]; t++) {
            UITableView *table = [tables objectAtIndex:t];
            id<UITableViewDataSource> source = [table dataSource];
            if (![source respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) continue;
            Append(out, @"table %lu %@", (unsigned long)t, NSStringFromClass([table class]));
            for (NSInteger section = 0; section < (NSInteger)[table numberOfSections]; section++) {
                for (NSInteger row = 0; row < (NSInteger)[table numberOfRowsInSection:section]; row++) {
                    NSIndexPath *ip = [NSIndexPath indexPathForRow:row inSection:section];
                    UITableViewCell *cell = [source tableView:table cellForRowAtIndexPath:ip];
                    if (!cell) continue;
                    NSString *text = [[cell textLabel] text];
                    if (![text length]) continue;
                    Append(out, @"  %d,%d %@%@ %@", (int)section, (int)row,
                           [cell isKindOfClass:[UITableViewCell class]] ? @"" : @"?",
                           [cell accessoryType] == UITableViewCellAccessoryCheckmark ? @"[x]" : @"[ ]",
                           text);
                }
            }
        }
        return;
    }
    if ([cmd isEqualToString:@"cellrow"] && [parts count] >= 4) {
        NSMutableArray *tables = [NSMutableArray array];
        if (w) CollectTables(w, tables);
        NSInteger t = [[parts objectAtIndex:1] integerValue];
        NSInteger s = [[parts objectAtIndex:2] integerValue];
        NSInteger r = [[parts objectAtIndex:3] integerValue];
        if (t < 0 || t >= (NSInteger)[tables count]) { Append(out, @"no such table"); return; }
        UITableView *table = [tables objectAtIndex:t];
        if (r < 0 || r >= (NSInteger)[table numberOfRowsInSection:s]) {
            Append(out, @"row out of range"); return;
        }
        NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:s];
        id<UITableViewDelegate> d = [table delegate];
        Append(out, @"selecting %@ in %@", ip, NSStringFromClass([table class]));
        if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
            [d tableView:table didSelectRowAtIndexPath:ip];
        return;
    }
    if ([cmd isEqualToString:@"dates"]) {
        // A day's label is lit when it is the one the strip has chosen: the
        // label's own colour is the app's, so it is printed beside its text.
        NSMutableArray *stack = [NSMutableArray arrayWithObject:[w rootViewController].view];
        while ([stack count]) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            NSString *text = ViewText(v);
            if ([text length] > 0 && [text length] <= 12 &&
                [text rangeOfCharacterFromSet:[NSCharacterSet lowercaseLetterCharacterSet]].location
                    == NSNotFound &&
                [v isKindOfClass:[UILabel class]]) {
                CGFloat r = 0, g = 0, b = 0, a = 0;
                [[(UILabel *)v textColor] getRed:&r green:&g blue:&b alpha:&a];
                CGPoint origin = ScreenOrigin(v);
                Append(out, @"date \"%@\" %.2f %.2f %.2f at %.0f,%.0f", text, r, g, b,
                       origin.x, origin.y);
            }
            [stack addObjectsFromArray:[v subviews]];
        }
        return;
    }
    if ([cmd isEqualToString:@"tapdate"] && [line length] > 8) {
        // A day's cell by its label: the strip is a horizontal table, so its
        // cells sit at rotated offsets a point cannot be guessed from, and the
        // cell is taken through its own table's delegate instead.
        NSString *want = [[line substringFromIndex:[@"tapdate " length]]
                           stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray *stack = [NSMutableArray arrayWithObject:[w rootViewController].view];
        UITableViewCell *cell = nil;
        UITableView *table = nil;
        while ([stack count] && !cell) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if ([v isKindOfClass:[UILabel class]] && [[ViewText(v) copy] isEqualToString:want]) {
                for (UIView *u = v; u && !cell; u = [u superview]) {
                    if (![u isKindOfClass:[UITableViewCell class]]) continue;
                    for (UIView *t = [u superview]; t; t = [t superview]) {
                        if (![t isKindOfClass:[UITableView class]]) continue;
                        cell = (UITableViewCell *)u;
                        table = (UITableView *)t;
                        break;
                    }
                }
            }
            [stack addObjectsFromArray:[v subviews]];
        }
        if (!cell) { Append(out, @"no date \"%@\"", want); return; }
        NSIndexPath *ip = [table indexPathForCell:cell];
        id<UITableViewDelegate> d = [table delegate];
        Append(out, @"date \"%@\" cell %@", want, ip);
        if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
            [d tableView:table didSelectRowAtIndexPath:ip];
        return;
    }
    if ([cmd isEqualToString:@"panel"] && [parts count] >= 2) {
        // The iPad's board is a strip of panels side by side, and a panel
        // loads its page when the strip scrolls to it: the panel's own header
        // label names it, and its enclosing scroll view takes the offset a
        // swipe takes, with the delegate's own callbacks.
        NSString *needle = [[line substringFromIndex:[@"panel " length]]
                             stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        UIView *hit = FindByText(w, needle);
        UIView *panel = hit;
        while (panel && ![NSStringFromClass([panel class]) hasSuffix:@"Panel"])
            panel = [panel superview];
        if (!panel) { Append(out, @"no panel headed \"%@\"", needle); return; }
        UIView *strip = [panel superview];
        while (strip && ![strip isKindOfClass:[UIScrollView class]]) strip = [strip superview];
        if (!strip) { Append(out, @"the panel is not in a strip"); return; }
        UIScrollView *scroll = (UIScrollView *)strip;
        CGPoint origin = [panel frame].origin;
        [scroll setContentOffset:origin animated:NO];
        id<UIScrollViewDelegate> delegate = [scroll delegate];
        if ([delegate respondsToSelector:@selector(scrollViewDidScroll:)])
            [delegate scrollViewDidScroll:scroll];
        if ([delegate respondsToSelector:@selector(scrollViewDidEndDecelerating:)])
            [delegate scrollViewDidEndDecelerating:scroll];
        Append(out, @"panel \"%@\" at %.0f,%.0f in %@", needle, origin.x, origin.y,
               NSStringFromClass([scroll class]));
        return;
    }
    if ([cmd isEqualToString:@"segment"] && [parts count] >= 2) {
        // A board's tabs are a segmented control, and selecting its segment is
        // the app's own path: a control press is not a touch-up inside it.
        NSString *needle = [[line substringFromIndex:[@"segment " length]]
                             stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray *stack = [NSMutableArray arrayWithObject:[w rootViewController].view];
        while ([stack count]) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if ([v isKindOfClass:[UISegmentedControl class]]) {
                UISegmentedControl *seg = (UISegmentedControl *)v;
                for (NSUInteger i = 0; i < [seg numberOfSegments]; i++) {
                    NSString *title = [seg titleForSegmentAtIndex:i];
                    if (![title length]) continue;
                    if ([title caseInsensitiveCompare:needle] != NSOrderedSame) continue;
                    [seg setSelectedSegmentIndex:(NSInteger)i];
                    [seg sendActionsForControlEvents:UIControlEventValueChanged];
                    Append(out, @"segment %lu shows \"%@\"", (unsigned long)i, title);
                    return;
                }
            }
            [stack addObjectsFromArray:[v subviews]];
        }
        Append(out, @"no segment shows \"%@\"", needle);
        return;
    }
    if ([cmd isEqualToString:@"state"]) {
        UIViewController *container = nil;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:[w rootViewController]];
        while ([stack count] && !container) {
            UIViewController *vc = [stack lastObject];
            [stack removeLastObject];
            if ([vc respondsToSelector:@selector(isMenuShowing)] &&
                [vc respondsToSelector:@selector(toggleMenu)]) { container = vc; break; }
            [stack addObjectsFromArray:[vc childViewControllers]];
            if ([vc presentedViewController]) [stack addObject:[vc presentedViewController]];
        }
        if (!container) { Append(out, @"no drawer container"); return; }
        Append(out, @"menu showing=%d", (int)[(id<ESPNDrawerMenu>)container isMenuShowing]);
        return;
    }
    if ([cmd isEqualToString:@"back"]) {
        UIViewController *root = [w rootViewController];
        UINavigationController *nav = nil;
        for (UIViewController *vc = [root presentedViewController]; vc && !nav;
             vc = [vc presentedViewController]) {
            if ([vc isKindOfClass:[UINavigationController class]]) nav = (UINavigationController *)vc;
        }
        if (!nav && [root isKindOfClass:[UINavigationController class]])
            nav = (UINavigationController *)root;
        if (!nav) {
            // Drawer container: the visible navigation controller sits on screen.
            UIView *found = nil;
            NSMutableArray *stack = [NSMutableArray arrayWithObject:w];
            while ([stack count] && !found) {
                UIView *v = [stack lastObject];
                [stack removeLastObject];
                if ([v isKindOfClass:[UINavigationBar class]]) { found = v; break; }
                [stack addObjectsFromArray:[v subviews]];
            }
            if (found) {
                UIResponder *r = [found nextResponder];
                while (r && ![r isKindOfClass:[UINavigationController class]]) r = [r nextResponder];
                UIViewController *vc = (UIViewController *)r;
                if ([vc isKindOfClass:[UINavigationController class]]) nav = (UINavigationController *)vc;
            }
        }
        if (!nav) { Append(out, @"no navigation controller"); return; }
        Append(out, @"popping %@", NSStringFromClass([[nav topViewController] class]));
        [nav popViewControllerAnimated:YES];
        return;
    }
    if ([cmd isEqualToString:@"list"] && [parts count] >= 2) {
        Class cls = NSClassFromString([parts objectAtIndex:1]);
        if (!cls) { Append(out, @"no class %@", [parts objectAtIndex:1]); return; }
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        Append(out, @"%@: %u methods", NSStringFromClass(cls), count);
        for (unsigned int i = 0; i < count; i++)
            Append(out, @"  %s", sel_getName(method_getName(methods[i])));
        if (methods) free(methods);
        return;
    }
    if ([cmd isEqualToString:@"store"] || [cmd isEqualToString:@"fav"]) {
        FavouritesFn favourites = (FavouritesFn)dlsym(RTLD_DEFAULT, "ESPNFavourites");
        TeamsFn teams = (TeamsFn)dlsym(RTLD_DEFAULT, "ESPNFavouriteTeams");
        LeaguesFn leagues = (LeaguesFn)dlsym(RTLD_DEFAULT, "ESPNFavouriteLeagues");
        ContainsFn contains = (ContainsFn)dlsym(RTLD_DEFAULT, "ESPNFavouriteContains");
        ToggleFn toggle = (ToggleFn)dlsym(RTLD_DEFAULT, "ESPNFavouriteToggle");
        CountFn count = (CountFn)dlsym(RTLD_DEFAULT, "ESPNFavouriteCount");
        BoolFn startOn = (BoolFn)dlsym(RTLD_DEFAULT, "ESPNStartAlertsEnabled");
        BoolFn finalOn = (BoolFn)dlsym(RTLD_DEFAULT, "ESPNFinalAlertsEnabled");
        BoolFn testDue = (BoolFn)dlsym(RTLD_DEFAULT, "ESPNTestNoticeDue");
        IntervalFn interval = (IntervalFn)dlsym(RTLD_DEFAULT, "ESPNCheckInterval");
        StringFn defaultSport = (StringFn)dlsym(RTLD_DEFAULT, "ESPNDefaultSport");
        CachedTeamsFn cached = (CachedTeamsFn)dlsym(RTLD_DEFAULT, "ESPNCachedTeams");
        if (!favourites || !teams || !count || !toggle) {
            Append(out, @"the store is not loaded");
            return;
        }
        if ([parts count] >= 3) {
            NSString *slug = [parts objectAtIndex:1];
            NSString *teamId = [parts objectAtIndex:2];
            NSString *abbr = @"", *name = @"";
            for (NSDictionary *team in [cached(slug) objectForKey:@"teams"]) {
                if (![[team objectForKey:@"id"] isEqualToString:teamId]) continue;
                abbr = [team objectForKey:@"abbreviation"] ?: @"";
                name = [team objectForKey:@"name"] ?: @"";
            }
            BOOL had = contains(slug, teamId);
            toggle(slug, teamId, abbr, name);
            Append(out, @"%@ %@:%@ %@ (%d left)", had ? @"removed" : @"added",
                   slug, teamId, [name length] ? name : @"?", (int)count());
            return;
        }
        Append(out, @"default sport=%@ start=%d final=%d every=%.0fs test=%d count=%d",
               defaultSport() ?: @"nil", (int)startOn(), (int)finalOn(),
               interval(), (int)testDue(), (int)count());
        for (NSString *slug in leagues()) {
            NSMutableString *names = [NSMutableString string];
            for (NSDictionary *team in teams(slug))
                [names appendFormat:@"%@:%@ ", [team objectForKey:@"id"],
                 [team objectForKey:@"name"]];
            Append(out, @"  fav %@ %@", slug, names);
        }
        for (NSString *path in [NSArray arrayWithObjects:
                                [@"/var/mobile/Library/Preferences" stringByAppendingPathComponent:
                                 @"dev.kerthmfy.respn.plist"],
                                [[[NSHomeDirectory() stringByAppendingPathComponent:
                                   @"Library/Preferences"] stringByAppendingPathComponent:
                                  @"dev.kerthmfy.respn.plist"] copy], nil]) {
            NSDictionary *attrs = [[NSFileManager defaultManager]
                                    attributesOfItemAtPath:path error:NULL];
            Append(out, @"  %@ %@", [attrs objectForKey:NSFileModificationDate] ?: @"-", path);
        }
        return;
    }
    if ([cmd isEqualToString:@"teams"] && [parts count] >= 2) {
        CachedTeamsFn cached = (CachedTeamsFn)dlsym(RTLD_DEFAULT, "ESPNCachedTeams");
        if (!cached) { Append(out, @"the store is not loaded"); return; }
        NSString *slug = [parts objectAtIndex:1];
        NSDictionary *cache = cached(slug);
        NSArray *list = [cache objectForKey:@"teams"];
        Append(out, @"%@ %lu cached at %@", slug, (unsigned long)[list count],
               [cache objectForKey:@"at"] ?: @"never");
        for (NSDictionary *team in list)
            Append(out, @"  %@ %@ %@", [team objectForKey:@"id"],
                   [team objectForKey:@"abbreviation"], [team objectForKey:@"name"]);
        return;
    }
    if ([cmd isEqualToString:@"notices"]) {
        DictionaryFn seen = (DictionaryFn)dlsym(RTLD_DEFAULT, "ESPNSeenNotices");
        DictionaryFn scheduled = (DictionaryFn)dlsym(RTLD_DEFAULT, "ESPNScheduledStarts");
        if (!seen || !scheduled) { Append(out, @"the notifier is not loaded"); return; }
        Append(out, @"asked for: %lu", (unsigned long)[scheduled() count]);
        for (NSString *event in scheduled())
            Append(out, @"  %@ for %@", event, [scheduled() objectForKey:event]);
        Append(out, @"finals seen: %lu", (unsigned long)[seen() count]);
        for (NSString *key in seen()) Append(out, @"  %@", key);
        NSArray *queued = [[UIApplication sharedApplication] scheduledLocalNotifications];
        Append(out, @"iOS queue: %lu", (unsigned long)[queued count]);
        for (UILocalNotification *note in queued)
            Append(out, @"  %@ %@", [note fireDate],
                   [[note userInfo] objectForKey:@"key"] ?: [note alertBody]);
        return;
    }
    if ([cmd isEqualToString:@"tick"] || [cmd isEqualToString:@"testnotice"]) {
        Class notifier = NSClassFromString(@"ESPNNotifier");
        if (![notifier respondsToSelector:@selector(tick:)]) {
            Append(out, @"the notifier is not loaded");
            return;
        }
        if ([cmd isEqualToString:@"testnotice"]) {
            SetBoolFn due = (SetBoolFn)dlsym(RTLD_DEFAULT, "ESPNSetTestNoticeDue");
            if (!due) { Append(out, @"the store is not loaded"); return; }
            due(YES);
        }
        [notifier performSelector:@selector(tick:) withObject:nil];
        Append(out, @"%@, ticked", [cmd isEqualToString:@"testnotice"] ? @"test notice due" : @"tick");
        return;
    }
    if ([cmd isEqualToString:@"windows"]) {
        for (UIWindow *win in [[UIApplication sharedApplication] windows]) {
            Append(out, @"window %.0f key=%d hidden=%d root=%@", [win windowLevel],
                   (int)[win isKeyWindow], (int)[win isHidden],
                   NSStringFromClass([[[win rootViewController] class] class]));
        }
        return;
    }
    if ([cmd isEqualToString:@"shot"]) { RenderShot(out); return; }

    Append(out, @"unknown command: %@", line);
}

static void Tick(void) {
    @autoreleasepool {
        NSString *raw = [NSString stringWithContentsOfFile:CmdPath()
                                                  encoding:NSUTF8StringEncoding
                                                     error:NULL];
        if ([raw length] == 0) return;
        // Consume first: a crash mid-command must not re-run it forever.
        [[NSFileManager defaultManager] removeItemAtPath:CmdPath() error:NULL];

        NSMutableString *out = [NSMutableString string];
        for (NSString *line in [raw componentsSeparatedByString:@"\n"]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([trimmed length] == 0 || [trimmed hasPrefix:@"#"]) continue;
            @try { RunCommand(trimmed, out); }
            @catch (NSException *e) { Append(out, @"exception: %@", e); }
        }
        [out writeToFile:OutPath() atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
}

// The timer has to outlive the constructor: a local dispatch_source_t under ARC
// is released at the end of %ctor, which cancels it before it can ever fire.
static dispatch_source_t gTicker = NULL;

static void StartTicker(void) {
    if (gTicker) return;
    gTicker = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                     dispatch_get_main_queue());
    if (!gTicker) return;
    dispatch_source_set_timer(gTicker, dispatch_time(DISPATCH_TIME_NOW, 0),
                              500 * NSEC_PER_MSEC, 100 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(gTicker, ^{ Tick(); });
    dispatch_resume(gTicker);
}

%ctor {
    @autoreleasepool {
        StartTicker();
        // Development marker: the channel proves it loaded, and whether its
        // ticker started, by leaving a line in the app's own Documents folder.
        [[NSString stringWithFormat:@"%@ ticker=%d\n", [NSDate date], (int)(gTicker != NULL)]
            writeToFile:[DocsPath() stringByAppendingPathComponent:@"espn-remote-loaded.txt"]
              atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) { StartTicker(); }];
    }
}
