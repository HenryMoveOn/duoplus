// Duo status bar preference bundle controller.
#import <Preferences/PSListController.h>
#import <Foundation/Foundation.h>

@interface PSSpecifier (DuoPrivate)
- (NSString *)propertyForKey:(NSString *)key;
@end

@interface DuoStatusRootListController : PSListController
@end

@implementation DuoStatusRootListController

- (NSArray *)specifiers {
    if (_specifiers == nil) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.qweasdhxy.statusplus/changed"),
                                         NULL, NULL, YES);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationItem.title = @"Duo状态栏";
}

@end
