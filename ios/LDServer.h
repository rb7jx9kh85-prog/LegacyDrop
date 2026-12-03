#import <Foundation/Foundation.h>

@class LDServer;

@protocol LDServerDelegate <NSObject>
- (void)server:(LDServer *)server approveFile:(NSString *)name size:(unsigned long long)size completion:(void (^)(BOOL accepted))completion;
- (void)server:(LDServer *)server progress:(NSString *)message;
- (void)serverDidChangeHistory:(LDServer *)server;
@end

@interface LDServer : NSObject
@property (nonatomic, weak) id<LDServerDelegate> delegate;
@property (nonatomic, readonly) NSString *pairCode;
@property (nonatomic, readonly) NSString *certificateFingerprint;
@property (nonatomic, readonly) NSString *localAddress;
@property (nonatomic, readonly) NSString *storagePath;
@property (nonatomic, readonly) BOOL running;
- (BOOL)start:(NSError **)error;
- (void)stop;
- (BOOL)rotatePairCode;
- (NSArray *)history;
- (void)addLocalFile:(NSString *)path;
@end
