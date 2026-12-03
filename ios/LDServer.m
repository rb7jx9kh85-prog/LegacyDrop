#import "LDServer.h"
#import <AssetsLibrary/AssetsLibrary.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <Security/SecureTransport.h>
#import <UIKit/UIKit.h>
#import <arpa/inet.h>
#import <dlfcn.h>
#import <errno.h>
#import <fcntl.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <sys/stat.h>
#import <unistd.h>

static const int LDPort = 48320;
static const unsigned long long LDMaxUpload = 2147483648ULL;

static OSStatus LDSSLReadCallback(SSLConnectionRef connection, void *data, size_t *length) {
    int fd = (int)(intptr_t)connection;
    size_t wanted = *length, done = 0;
    OSStatus result = noErr;
    while (done < wanted) {
        ssize_t n = recv(fd, (uint8_t *)data + done, wanted - done, 0);
        if (n > 0) { done += (size_t)n; continue; }
        if (n < 0 && errno == EINTR) continue;
        result = n == 0 ? errSSLClosedGraceful : ((errno == EAGAIN || errno == EWOULDBLOCK) ? errSSLWouldBlock : errSSLClosedAbort);
        break;
    }
    *length = done;
    return result;
}

static OSStatus LDSSLWriteCallback(SSLConnectionRef connection, const void *data, size_t *length) {
    int fd = (int)(intptr_t)connection;
    size_t wanted = *length, done = 0;
    OSStatus result = noErr;
    while (done < wanted) {
        ssize_t n = send(fd, (const uint8_t *)data + done, wanted - done, 0);
        if (n > 0) { done += (size_t)n; continue; }
        if (n < 0 && errno == EINTR) continue;
        result = (errno == EAGAIN || errno == EWOULDBLOCK) ? errSSLWouldBlock : errSSLClosedAbort;
        break;
    }
    *length = done;
    return result;
}

static BOOL LDWriteAll(SSLContextRef ssl, const void *bytes, NSUInteger length) {
    const uint8_t *cursor = bytes;
    while (length > 0) {
        size_t written = 0;
        OSStatus status = SSLWrite(ssl, cursor, length, &written);
        cursor += written;
        length -= written;
        if (status != noErr && status != errSSLWouldBlock) return NO;
        if (written == 0 && status == noErr) return NO;
    }
    return YES;
}

static NSInteger LDReadSome(SSLContextRef ssl, void *buffer, size_t capacity) {
    size_t readBytes = 0;
    OSStatus status = SSLRead(ssl, buffer, capacity, &readBytes);
    if (readBytes > 0) return (NSInteger)readBytes;
    if (status == errSSLWouldBlock) return 0;
    return -1;
}

static NSData *LDJSON(id value) {
    return [NSJSONSerialization dataWithJSONObject:value options:0 error:NULL] ?: [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
}

static BOOL LDSendResponse(SSLContextRef ssl, int status, NSString *type, NSData *body, NSDictionary *extraHeaders) {
    NSString *reason = status == 200 ? @"OK" : status == 201 ? @"Created" : status == 400 ? @"Bad Request" : status == 403 ? @"Forbidden" : status == 404 ? @"Not Found" : status == 413 ? @"Payload Too Large" : @"Error";
    NSMutableString *headers = [NSMutableString stringWithFormat:@"HTTP/1.1 %d %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n", status, reason, type, (unsigned long)body.length];
    for (NSString *key in extraHeaders) [headers appendFormat:@"%@: %@\r\n", key, extraHeaders[key]];
    [headers appendString:@"\r\n"];
    NSData *encoded = [headers dataUsingEncoding:NSUTF8StringEncoding];
    return LDWriteAll(ssl, encoded.bytes, encoded.length) && LDWriteAll(ssl, body.bytes, body.length);
}

static NSString *LDSafeName(NSString *raw) {
    NSString *decoded = [raw stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: raw;
    decoded = [[decoded stringByReplacingOccurrencesOfString:@"\\" withString:@"/"] lastPathComponent];
    NSMutableString *clean = [NSMutableString string];
    for (NSUInteger i = 0; i < decoded.length && clean.length < 120; i++) {
        unichar c = [decoded characterAtIndex:i];
        if (c >= 32 && c != 127 && c != '/' && c != ':') [clean appendFormat:@"%C", c];
    }
    if (clean.length == 0 || [clean isEqualToString:@"."] || [clean isEqualToString:@".."] ) return nil;
    return clean;
}

static NSString *LDIPv4Address(void) {
    struct ifaddrs *list = NULL;
    NSString *result = nil;
    if (getifaddrs(&list) != 0) return nil;
    for (struct ifaddrs *item = list; item; item = item->ifa_next) {
        if (!item->ifa_addr || item->ifa_addr->sa_family != AF_INET || ![[NSString stringWithUTF8String:item->ifa_name] isEqualToString:@"en0"]) continue;
        char address[INET_ADDRSTRLEN];
        if (inet_ntop(AF_INET, &((struct sockaddr_in *)item->ifa_addr)->sin_addr, address, sizeof(address))) result = [NSString stringWithUTF8String:address];
    }
    freeifaddrs(list);
    return result;
}

@interface LDServer ()
@property (nonatomic, readwrite, strong) NSString *pairCode;
@property (nonatomic, readwrite, strong) NSString *certificateFingerprint;
@property (nonatomic, readwrite, strong) NSString *localAddress;
@property (nonatomic, readwrite, strong) NSString *storagePath;
@property (nonatomic, readwrite) BOOL running;
@property (nonatomic, strong) NSArray *identityChain;
@property (nonatomic, strong) id bonjour;
@property (nonatomic) int listenFD;
@property (nonatomic) NSUInteger failedCodes;
@property (nonatomic) CFAbsoluteTime lockedUntil;
@property (nonatomic, strong) ALAssetsLibrary *assetsLibrary;
@end

@implementation LDServer

- (instancetype)init {
    if ((self = [super init])) {
        _listenFD = -1;
        _storagePath = @"/var/mobile/Media/LegacyDrop";
        _assetsLibrary = [ALAssetsLibrary new];
        if (![self rotatePairCode]) return nil;
    }
    return self;
}

- (BOOL)loadIdentity:(NSError **)error {
    NSString *path = @"/var/mobile/Library/LegacyDrop/identity.p12";
    NSData *pkcs12 = [NSData dataWithContentsOfFile:path];
    if (!pkcs12) {
        if (error) *error = [NSError errorWithDomain:@"LegacyDrop" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Certificat absent. Réinstaller le paquet LegacyDrop."}];
        return NO;
    }
    CFArrayRef imported = NULL;
    NSDictionary *options = @{(__bridge id)kSecImportExportPassphrase: @"legacydrop-local"};
    OSStatus status = SecPKCS12Import((__bridge CFDataRef)pkcs12, (__bridge CFDictionaryRef)options, &imported);
    if (status != errSecSuccess || !imported) {
        if (error) *error = [NSError errorWithDomain:@"LegacyDrop" code:status userInfo:@{NSLocalizedDescriptionKey: @"Certificat TLS illisible."}];
        return NO;
    }
    NSArray *items = CFBridgingRelease(imported);
    NSDictionary *first = [items firstObject];
    id identity = first[(__bridge id)kSecImportItemIdentity];
    NSArray *certs = first[(__bridge id)kSecImportItemCertChain];
    if (!identity || certs.count == 0) return NO;
    self.identityChain = [@[identity] arrayByAddingObjectsFromArray:certs];
    SecCertificateRef cert = (__bridge SecCertificateRef)certs[0];
    NSData *der = CFBridgingRelease(SecCertificateCopyData(cert));
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(der.bytes, (CC_LONG)der.length, digest);
    NSMutableArray *hex = [NSMutableArray array];
    for (NSUInteger i = 0; i < sizeof(digest); i++) [hex addObject:[NSString stringWithFormat:@"%02X", digest[i]]];
    self.certificateFingerprint = [hex componentsJoinedByString:@":"];
    return YES;
}

- (BOOL)start:(NSError **)error {
    if (self.running) return YES;
    if (![self loadIdentity:error]) return NO;
    if (![self rotatePairCode]) return NO;
    [[NSFileManager defaultManager] createDirectoryAtPath:self.storagePath withIntermediateDirectories:YES attributes:nil error:NULL];
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    struct sockaddr_in address = {0};
    address.sin_len = sizeof(address);
    address.sin_family = AF_INET;
    address.sin_port = htons(LDPort);
    address.sin_addr.s_addr = htonl(INADDR_ANY);
    if (bind(fd, (struct sockaddr *)&address, sizeof(address)) != 0 || listen(fd, 8) != 0) {
        close(fd);
        if (error) *error = [NSError errorWithDomain:@"LegacyDrop" code:2 userInfo:@{NSLocalizedDescriptionKey: @"Port réseau indisponible."}];
        return NO;
    }
    self.listenFD = fd;
    self.running = YES;
    self.localAddress = LDIPv4Address();
    Class bonjourClass = NSClassFromString(@"NSNetService");
    if (bonjourClass) {
        self.bonjour = [[bonjourClass alloc] initWithDomain:@"local." type:@"_legacydrop._tcp." name:[[UIDevice currentDevice] name] port:LDPort];
        [self.bonjour publish];
    }
    dispatch_queue_t queue = dispatch_queue_create("com.legacydrop.server", DISPATCH_QUEUE_SERIAL);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (self.running) {
            int client = accept(fd, NULL, NULL);
            if (client < 0) { if (errno == EINTR) continue; break; }
            dispatch_async(queue, ^{ [self handleClient:client]; });
        }
    });
    return YES;
}

- (void)stop {
    self.running = NO;
    [self.bonjour stop];
    self.bonjour = nil;
    if (self.listenFD >= 0) { shutdown(self.listenFD, SHUT_RDWR); close(self.listenFD); self.listenFD = -1; }
}

- (BOOL)rotatePairCode {
    uint32_t randomNumber = 0;
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(randomNumber), (uint8_t *)&randomNumber) != errSecSuccess) return NO;
    @synchronized(self) {
        self.pairCode = [NSString stringWithFormat:@"%06u", randomNumber % 1000000];
        self.failedCodes = 0;
        self.lockedUntil = 0;
    }
    return YES;
}

- (void)report:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{ [self.delegate server:self progress:message]; });
}

- (BOOL)validCode:(NSString *)code {
    @synchronized(self) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now < self.lockedUntil) return NO;
        const char *expected = self.pairCode.UTF8String;
        const char *received = code.UTF8String ?: "";
        unsigned int difference = (unsigned int)(strlen(received) ^ 6);
        size_t receivedLength = strlen(received);
        for (NSUInteger i = 0; i < 6; i++) difference |= ((unsigned char)expected[i] ^ (unsigned char)(i < receivedLength ? received[i] : 0));
        if (difference == 0) { self.failedCodes = 0; return YES; }
        self.failedCodes++;
        if (self.failedCodes >= 5) { self.lockedUntil = now + 60; self.failedCodes = 0; }
        return NO;
    }
}

- (void)handleClient:(int)fd {
    struct timeval timeout = {30, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    SSLContextRef ssl = SSLCreateContext(NULL, kSSLServerSide, kSSLStreamType);
    if (!ssl) { close(fd); return; }
    SSLSetIOFuncs(ssl, LDSSLReadCallback, LDSSLWriteCallback);
    SSLSetConnection(ssl, (SSLConnectionRef)(intptr_t)fd);
    OSStatus certificateStatus = SSLSetCertificate(ssl, (__bridge CFArrayRef)self.identityChain);
    if (certificateStatus != noErr) NSLog(@"LegacyDrop: SSLSetCertificate failed: %d", (int)certificateStatus);
    SSLSetProtocolVersionMin(ssl, kTLSProtocol12);
    // TLSFix 1.1 shadows every SecureTransport context as a TLS client. Its
    // exported sh_free removes that shadow; the real server context remains.
    void (*forgetTLSFixShadow)(SSLContextRef) = dlsym(RTLD_DEFAULT, "sh_free");
    if (forgetTLSFixShadow) forgetTLSFixShadow(ssl);
    OSStatus handshake;
    do { handshake = SSLHandshake(ssl); } while (handshake == errSSLWouldBlock);
    if (handshake != noErr) NSLog(@"LegacyDrop: TLS handshake failed: %d", (int)handshake);
    if (handshake == noErr) [self serveRequest:ssl];
    SSLClose(ssl);
    CFRelease(ssl);
    close(fd);
}

- (void)serveRequest:(SSLContextRef)ssl {
    NSMutableData *received = [NSMutableData data];
    NSUInteger headerEnd = NSNotFound;
    uint8_t buffer[16384];
    while (received.length < 32768) {
        NSInteger n = LDReadSome(ssl, buffer, sizeof(buffer));
        if (n < 0) return;
        if (n == 0) continue;
        [received appendBytes:buffer length:(NSUInteger)n];
        const uint8_t *bytes = received.bytes;
        for (NSUInteger i = 3; i < received.length; i++) {
            if (bytes[i-3] == '\r' && bytes[i-2] == '\n' && bytes[i-1] == '\r' && bytes[i] == '\n') { headerEnd = i + 1; break; }
        }
        if (headerEnd != NSNotFound) break;
    }
    if (headerEnd == NSNotFound) return;
    NSData *headData = [received subdataWithRange:NSMakeRange(0, headerEnd)];
    NSString *head = [[NSString alloc] initWithData:headData encoding:NSUTF8StringEncoding];
    if (!head) return;
    NSArray *lines = [head componentsSeparatedByString:@"\r\n"];
    NSArray *parts = [lines[0] componentsSeparatedByString:@" "];
    if (parts.count != 3 || ![parts[2] hasPrefix:@"HTTP/1."]) return;
    NSString *method = parts[0], *target = parts[1];
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSRange colon = [lines[i] rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *key = [[lines[i] substringToIndex:colon.location] lowercaseString];
        NSString *value = [[lines[i] substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        headers[key] = value;
    }
    if ([method isEqualToString:@"GET"] && [target isEqualToString:@"/"]) {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"index" ofType:@"html"];
        NSData *page = [NSData dataWithContentsOfFile:path] ?: [NSData data];
        LDSendResponse(ssl, 200, @"text/html; charset=utf-8", page, nil);
        return;
    }
    if (![self validCode:headers[@"x-pair-code"]]) {
        LDSendResponse(ssl, 403, @"application/json", LDJSON(@{ @"error": @"Code incorrect ou temporairement bloqué" }), nil);
        return;
    }
    if ([method isEqualToString:@"GET"] && [target isEqualToString:@"/api/files"]) {
        NSMutableArray *files = [NSMutableArray array];
        for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:self.storagePath error:NULL]) {
            if ([name hasPrefix:@"."]) continue;
            NSString *path = [self.storagePath stringByAppendingPathComponent:name];
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
            if ([attributes[NSFileType] isEqualToString:NSFileTypeRegular]) [files addObject:@{ @"name": name, @"size": attributes[NSFileSize] ?: @0 }];
        }
        LDSendResponse(ssl, 200, @"application/json", LDJSON(files), nil);
        return;
    }
    if ([method isEqualToString:@"GET"] && [target hasPrefix:@"/api/download?name="]) {
        NSString *name = LDSafeName([target substringFromIndex:[@"/api/download?name=" length]]);
        NSString *path = name ? [self.storagePath stringByAppendingPathComponent:name] : nil;
        NSDictionary *attributes = path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL] : nil;
        if (![attributes[NSFileType] isEqualToString:NSFileTypeRegular]) { LDSendResponse(ssl, 404, @"text/plain", [NSData data], nil); return; }
        unsigned long long size = [attributes[NSFileSize] unsignedLongLongValue];
        NSString *response = [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %llu\r\nCache-Control: no-store\r\nContent-Disposition: attachment\r\nConnection: close\r\n\r\n", size];
        NSData *encoded = [response dataUsingEncoding:NSUTF8StringEncoding];
        if (!LDWriteAll(ssl, encoded.bytes, encoded.length)) return;
        NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
        while (file) {
            NSData *chunk = [file readDataOfLength:32768];
            if (!chunk.length || !LDWriteAll(ssl, chunk.bytes, chunk.length)) break;
        }
        [file closeFile];
        return;
    }
    if (![method isEqualToString:@"POST"] || ![target isEqualToString:@"/api/upload"]) { LDSendResponse(ssl, 404, @"text/plain", [NSData data], nil); return; }
    NSString *name = LDSafeName(headers[@"x-file-name"] ?: @"");
    NSString *lengthString = headers[@"content-length"];
    unsigned long long length = strtoull(lengthString.UTF8String ?: "", NULL, 10);
    if (!name || length == 0 || !lengthString) { LDSendResponse(ssl, 400, @"text/plain", [NSData data], nil); return; }
    if (length > LDMaxUpload) { LDSendResponse(ssl, 413, @"text/plain", [NSData data], nil); return; }
    dispatch_semaphore_t approval = dispatch_semaphore_create(0);
    __block BOOL allowed = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate server:self approveFile:name size:length completion:^(BOOL accepted) { allowed = accepted; dispatch_semaphore_signal(approval); }];
    });
    if (dispatch_semaphore_wait(approval, dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC)) != 0 || !allowed) {
        LDSendResponse(ssl, 403, @"application/json", LDJSON(@{ @"error": @"Refusé" }), nil);
        return;
    }
    if ([[headers[@"expect"] lowercaseString] isEqualToString:@"100-continue"]) {
        NSData *continueResponse = [@"HTTP/1.1 100 Continue\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
        if (!LDWriteAll(ssl, continueResponse.bytes, continueResponse.length)) return;
    }
    NSString *temporary = [self.storagePath stringByAppendingPathComponent:[NSString stringWithFormat:@".%@.part", [[NSUUID UUID] UUIDString]]];
    int file = open(temporary.fileSystemRepresentation, O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (file < 0) { LDSendResponse(ssl, 500, @"text/plain", [NSData data], nil); return; }
    NSUInteger initialLength = received.length - headerEnd;
    unsigned long long copied = 0;
    BOOL success = YES;
    if (initialLength) {
        NSUInteger take = (NSUInteger)MIN((unsigned long long)initialLength, length);
        success = write(file, (const uint8_t *)received.bytes + headerEnd, take) == (ssize_t)take;
        copied += take;
    }
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    CFAbsoluteTime lastReport = started;
    while (success && copied < length) {
        NSInteger n = LDReadSome(ssl, buffer, (size_t)MIN((unsigned long long)sizeof(buffer), length - copied));
        if (n < 0) { success = NO; break; }
        if (n == 0) continue;
        success = write(file, buffer, (size_t)n) == n;
        copied += (unsigned long long)n;
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - lastReport > 0.25) {
            double speed = copied / MAX(now - started, 0.001) / 1024.0;
            [self report:[NSString stringWithFormat:@"Réception %@ : %.0f %% · %.0f Ko/s", name, 100.0 * copied / length, speed]];
            lastReport = now;
        }
    }
    close(file);
    if (!success || copied != length) { unlink(temporary.fileSystemRepresentation); [self report:@"Transfert annulé ou interrompu"]; return; }
    NSString *destination = [self uniquePathForName:name];
    if (rename(temporary.fileSystemRepresentation, destination.fileSystemRepresentation) != 0) {
        unlink(temporary.fileSystemRepresentation);
        LDSendResponse(ssl, 500, @"text/plain", [NSData data], nil);
        return;
    }
    [self recordName:[destination lastPathComponent] size:length direction:@"reçu"];
    [self saveToCameraRollIfMedia:destination];
    [self report:[NSString stringWithFormat:@"Reçu : %@", [destination lastPathComponent]]];
    LDSendResponse(ssl, 201, @"application/json", LDJSON(@{ @"name": [destination lastPathComponent] }), nil);
}

- (NSString *)uniquePathForName:(NSString *)name {
    NSString *base = [name stringByDeletingPathExtension];
    NSString *ext = [name pathExtension];
    NSString *candidate = [self.storagePath stringByAppendingPathComponent:name];
    for (NSUInteger i = 2; [[NSFileManager defaultManager] fileExistsAtPath:candidate]; i++) {
        NSString *suffixed = ext.length ? [NSString stringWithFormat:@"%@ (%lu).%@", base, (unsigned long)i, ext] : [NSString stringWithFormat:@"%@ (%lu)", base, (unsigned long)i];
        candidate = [self.storagePath stringByAppendingPathComponent:suffixed];
    }
    return candidate;
}

- (void)saveToCameraRollIfMedia:(NSString *)path {
    NSString *ext = [[path pathExtension] lowercaseString];
    if ([@[@"jpg", @"jpeg", @"png", @"gif"] containsObject:ext]) {
        unsigned long long bytes = [[[[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL] objectForKey:NSFileSize] unsignedLongLongValue];
        if (bytes > 25 * 1024 * 1024) { [self report:@"Image reçue dans Filza ; trop volumineuse pour la copier dans Photos"]; return; }
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (data) [self.assetsLibrary writeImageDataToSavedPhotosAlbum:data metadata:nil completionBlock:^(NSURL *url, NSError *error) {
            if (error) [self report:@"Fichier reçu, mais copie dans Photos impossible"];
        }];
    } else if ([@[@"mov", @"mp4", @"m4v"] containsObject:ext]) {
        [self.assetsLibrary writeVideoAtPathToSavedPhotosAlbum:[NSURL fileURLWithPath:path] completionBlock:^(NSURL *url, NSError *error) {
            if (error) [self report:@"Vidéo reçue, mais copie dans Photos impossible"];
        }];
    }
}

- (NSString *)historyPath { return [self.storagePath stringByAppendingPathComponent:@".history.plist"]; }

- (NSArray *)history { return [NSArray arrayWithContentsOfFile:[self historyPath]] ?: @[]; }

- (void)recordName:(NSString *)name size:(unsigned long long)size direction:(NSString *)direction {
    NSMutableArray *entries = [[self history] mutableCopy];
    [entries insertObject:@{ @"name": name, @"size": @(size), @"direction": direction, @"date": [NSDate date] } atIndex:0];
    if (entries.count > 100) [entries removeObjectsInRange:NSMakeRange(100, entries.count - 100)];
    [entries writeToFile:[self historyPath] atomically:YES];
    dispatch_async(dispatch_get_main_queue(), ^{ [self.delegate serverDidChangeHistory:self]; });
}

- (void)addLocalFile:(NSString *)path {
    NSString *name = LDSafeName([path lastPathComponent]);
    if (!name) return;
    NSString *destination = [self uniquePathForName:name];
    if ([[NSFileManager defaultManager] copyItemAtPath:path toPath:destination error:NULL]) {
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:destination error:NULL];
        [self recordName:[destination lastPathComponent] size:[attributes[NSFileSize] unsignedLongLongValue] direction:@"ajouté"];
    }
}

@end
