#import <UIKit/UIKit.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import "LDServer.h"

@interface LDAppDelegate : UIResponder <UIApplicationDelegate, LDServerDelegate, UIAlertViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIViewController *controller;
@property (nonatomic, strong) LDServer *server;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *addressLabel;
@property (nonatomic, strong) UILabel *codeLabel;
@property (nonatomic, strong) UILabel *fingerprintLabel;
@property (nonatomic, strong) UITableView *historyTable;
@property (nonatomic, strong) NSArray *entries;
@property (nonatomic, copy) void (^approvalCompletion)(BOOL);
@property (nonatomic, strong) NSTimer *codeTimer;
@end

@implementation LDAppDelegate

- (UILabel *)labelWithFrame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = font;
    label.textColor = color;
    label.backgroundColor = [UIColor clearColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return label;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.server = [LDServer new];
    self.server.delegate = self;
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.controller = [UIViewController new];
    self.controller.title = @"LegacyDrop";
    self.controller.view.backgroundColor = [UIColor colorWithRed:0.92 green:0.94 blue:0.97 alpha:1];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:self.controller];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    CGFloat width = self.controller.view.bounds.size.width;
    self.statusLabel = [self labelWithFrame:CGRectMake(15, 10, width-30, 36) font:[UIFont boldSystemFontOfSize:14] color:[UIColor darkGrayColor]];
    self.statusLabel.text = @"Initialisation…";
    [self.controller.view addSubview:self.statusLabel];
    self.addressLabel = [self labelWithFrame:CGRectMake(15, 51, width-30, 38) font:[UIFont systemFontOfSize:15] color:[UIColor blackColor]];
    [self.controller.view addSubview:self.addressLabel];
    self.codeLabel = [self labelWithFrame:CGRectMake(15, 90, width-30, 60) font:[UIFont boldSystemFontOfSize:32] color:[UIColor colorWithRed:0.09 green:0.31 blue:0.62 alpha:1]];
    [self.controller.view addSubview:self.codeLabel];
    UILabel *hint = [self labelWithFrame:CGRectMake(15, 145, width-30, 32) font:[UIFont systemFontOfSize:12] color:[UIColor grayColor]];
    hint.text = @"Code temporaire : à saisir dans le navigateur";
    [self.controller.view addSubview:hint];
    self.fingerprintLabel = [self labelWithFrame:CGRectMake(15, 178, width-30, 65) font:[UIFont systemFontOfSize:10] color:[UIColor darkGrayColor]];
    [self.controller.view addSubview:self.fingerprintLabel];
    UIButton *photo = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    photo.frame = CGRectMake(20, 247, width-40, 40);
    photo.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [photo setTitle:@"Ajouter une photo ou une vidéo" forState:UIControlStateNormal];
    [photo addTarget:self action:@selector(addPhoto) forControlEvents:UIControlEventTouchUpInside];
    [self.controller.view addSubview:photo];
    UILabel *historyTitle = [self labelWithFrame:CGRectMake(15, 287, width-30, 28) font:[UIFont boldSystemFontOfSize:14] color:[UIColor darkGrayColor]];
    historyTitle.text = @"Fichiers disponibles et historique";
    [self.controller.view addSubview:historyTitle];
    self.historyTable = [[UITableView alloc] initWithFrame:CGRectMake(0, 317, width, MAX(80, self.controller.view.bounds.size.height-317)) style:UITableViewStylePlain];
    self.historyTable.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.historyTable.dataSource = self;
    self.historyTable.delegate = self;
    [self.controller.view addSubview:self.historyTable];
    [self startServer];
    return YES;
}

- (void)startServer {
    NSError *error = nil;
    if (![self.server start:&error]) {
        self.statusLabel.text = error.localizedDescription ?: @"Serveur indisponible";
        return;
    }
    self.statusLabel.text = @"Prêt sur le réseau Wi-Fi local";
    self.addressLabel.text = self.server.localAddress ? [NSString stringWithFormat:@"https://%@:48320", self.server.localAddress] : @"Connectez l’iPhone au Wi-Fi";
    self.codeLabel.text = self.server.pairCode;
    [self.codeTimer invalidate];
    self.codeTimer = [NSTimer scheduledTimerWithTimeInterval:600 target:self selector:@selector(refreshPairCode) userInfo:nil repeats:YES];
    self.fingerprintLabel.text = [NSString stringWithFormat:@"Empreinte TLS SHA-256 :\n%@", self.server.certificateFingerprint ?: @"indisponible"];
    self.entries = [self.server history];
    [self.historyTable reloadData];
}

- (void)refreshPairCode {
    if ([self.server rotatePairCode]) self.codeLabel.text = self.server.pairCode;
}

- (void)applicationDidEnterBackground:(UIApplication *)application { [self.codeTimer invalidate]; self.codeTimer = nil; [self.server stop]; }
- (void)applicationWillEnterForeground:(UIApplication *)application { [self startServer]; }
- (void)applicationWillTerminate:(UIApplication *)application { [self.codeTimer invalidate]; [self.server stop]; }

- (void)addPhoto {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) return;
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[(__bridge NSString *)kUTTypeImage, (__bridge NSString *)kUTTypeMovie];
    picker.delegate = self;
    [self.controller presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    NSString *type = info[UIImagePickerControllerMediaType];
    if ([type isEqualToString:(__bridge NSString *)kUTTypeMovie]) {
        NSURL *url = info[UIImagePickerControllerMediaURL];
        if (url) [self.server addLocalFile:url.path];
    } else {
        UIImage *image = info[UIImagePickerControllerOriginalImage];
        NSData *data = UIImageJPEGRepresentation(image, 0.95);
        NSString *temp = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"photo-%@.jpg", [[NSUUID UUID] UUIDString]]];
        if ([data writeToFile:temp atomically:YES]) { [self.server addLocalFile:temp]; [[NSFileManager defaultManager] removeItemAtPath:temp error:NULL]; }
    }
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)server:(LDServer *)server approveFile:(NSString *)name size:(unsigned long long)size completion:(void (^)(BOOL))completion {
    self.approvalCompletion = completion;
    NSString *message = [NSString stringWithFormat:@"Recevoir %@ (%.1f Mo) ?", name, size / 1048576.0];
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"Transfert entrant" message:message delegate:self cancelButtonTitle:@"Refuser" otherButtonTitles:@"Accepter", nil];
    [alert show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (self.approvalCompletion) { self.approvalCompletion(buttonIndex == 1); self.approvalCompletion = nil; }
}

- (void)server:(LDServer *)server progress:(NSString *)message { self.statusLabel.text = message; }
- (void)serverDidChangeHistory:(LDServer *)server { self.entries = [server history]; [self.historyTable reloadData]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.entries.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"File"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"File"];
    NSDictionary *entry = self.entries[indexPath.row];
    cell.textLabel.text = entry[@"name"];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %.1f Mo", entry[@"direction"], [entry[@"size"] doubleValue] / 1048576.0];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

@end
