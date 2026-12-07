// The alerts: favourite teams, their games, and the device's own local
// notifications. iOS 6 has no background execution to rely on, so this is a light
// timer in the running app, never a daemon:
//
//   game starts  queued with the device ahead of the game's own time, so they
//                arrive even after the app is closed, and withdrawn and queued
//                again if the game moves
//   final scores found by a check while the app runs, and posted at once, so
//                they cannot be promised once the app has been force-quit
//
// A notice that fires while the app is on screen would be swallowed by iOS (a
// local notification is handed to the delegate, not shown), so the delegate's own
// delivery method is taken over and draws the notice as a banner instead.

#import <Foundation/Foundation.h>

@interface ESPNNotifier : NSObject
// `handledKey` is the key that dylib's URL protocol marks its own requests
// with (RESPNHandled, RESPNPadHandled): without it the notifier's fetches would
// be held by that protocol and answered as the app's own pages.
+ (void)startWithHandledKey:(NSString *)handledKey;
@end
