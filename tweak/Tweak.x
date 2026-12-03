#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSString *LDShareFolder(void) { return @"/var/mobile/Media/LegacyDrop"; }

static NSString *LDUniqueSharePath(NSString *name) {
    name = [[name stringByReplacingOccurrencesOfString:@"\\" withString:@"/"] lastPathComponent];
    if (!name.length || [name isEqualToString:@"."] || [name isEqualToString:@".."] || name.length > 120) name = [NSString stringWithFormat:@"partage-%@", [[NSUUID UUID] UUIDString]];
    NSString *base = [name stringByDeletingPathExtension], *ext = [name pathExtension];
    NSString *path = [LDShareFolder() stringByAppendingPathComponent:name];
    for (NSUInteger i = 2; [[NSFileManager defaultManager] fileExistsAtPath:path]; i++) {
        NSString *candidate = ext.length ? [NSString stringWithFormat:@"%@ (%lu).%@", base, (unsigned long)i, ext] : [NSString stringWithFormat:@"%@ (%lu)", base, (unsigned long)i];
        path = [LDShareFolder() stringByAppendingPathComponent:candidate];
    }
    return path;
}

@interface LDShareActivity : UIActivity
@property (nonatomic, retain) NSArray *sharedItems;
@end

@implementation LDShareActivity

- (void)dealloc { self.sharedItems = nil; [super dealloc]; }

- (NSString *)activityType { return @"com.legacydrop.share"; }
- (NSString *)activityTitle { return @"LegacyDrop"; }
- (UIImage *)activityImage { return [UIImage imageWithContentsOfFile:@"/Applications/LegacyDrop.app/Icon.png"]; }

- (BOOL)canPerformWithActivityItems:(NSArray *)items {
    for (NSUInteger i = 0; i < [items count]; i++) {
        id item = [items objectAtIndex:i];
        if ([item isKindOfClass:[UIImage class]] || ([item isKindOfClass:[NSURL class]] && [item isFileURL]) || [item isKindOfClass:[NSString class]]) return YES;
    }
    return NO;
}

- (void)prepareWithActivityItems:(NSArray *)items { self.sharedItems = items; }

- (void)performActivity {
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:LDShareFolder() withIntermediateDirectories:YES attributes:nil error:NULL];
    BOOL copied = NO;
    for (NSUInteger i = 0; i < [self.sharedItems count]; i++) {
        id item = [self.sharedItems objectAtIndex:i];
        if ([item isKindOfClass:[UIImage class]]) {
            NSString *path = LDUniqueSharePath([NSString stringWithFormat:@"photo-%@.jpg", [[NSUUID UUID] UUIDString]]);
            NSData *jpeg = UIImageJPEGRepresentation(item, 0.90);
            if ([jpeg writeToFile:path atomically:YES]) copied = YES;
        } else if ([item isKindOfClass:[NSURL class]] && [item isFileURL]) {
            NSString *path = LDUniqueSharePath([item lastPathComponent]);
            if ([manager copyItemAtURL:item toURL:[NSURL fileURLWithPath:path] error:NULL]) copied = YES;
        } else if ([item isKindOfClass:[NSString class]]) {
            NSString *path = LDUniqueSharePath([NSString stringWithFormat:@"texte-%@.txt", [[NSUUID UUID] UUIDString]]);
            if ([item writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) copied = YES;
        }
    }
    [self activityDidFinish:copied];
    if (copied) [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"legacydrop://open"]];
}

@end

%hook UIActivityViewController

- (id)initWithActivityItems:(NSArray *)items applicationActivities:(NSArray *)activities {
    NSMutableArray *all = activities ? [[activities mutableCopy] autorelease] : [NSMutableArray array];
    [all addObject:[[[LDShareActivity alloc] init] autorelease]];
    return %orig(items, all);
}

%end
