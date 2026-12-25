// Reads what is playing anywhere on this Mac and controls it.
//
// Since macOS 15.4 only Apple's own processes may ask MediaRemote for this, so Perch loads
// this library into /usr/bin/perl, which is one. The route is public knowledge, documented by
// github.com/ungive/mediaremote-adapter. This implementation is original.
//
// Output: one JSON object per line on stdout, only when something changed.
// Input:  one command per line on stdin, for example "toggle" or "seek 42.5".
// The process ends when stdin closes, so it can never outlive Perch.

#import <CommonCrypto/CommonDigest.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <dlfcn.h>

typedef void (*RegisterFn)(dispatch_queue_t);
typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetFlagFn)(dispatch_queue_t, void (^)(BOOL));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef Boolean (*SendCommandFn)(int, NSDictionary *);
typedef void (*SetElapsedFn)(double);
typedef void (*SetModeFn)(int);
typedef void (*GetCommandsFn)(dispatch_queue_t, void (^)(NSArray *));
typedef int (*CommandNumberFn)(id);
typedef Boolean (*CommandEnabledFn)(id);

static struct {
    RegisterFn registerForNotifications;
    GetInfoFn getInfo;
    GetFlagFn getIsPlaying;
    GetClientFn getClient;
    SendCommandFn sendCommand;
    SetElapsedFn setElapsed;
    SetModeFn setShuffle, setRepeat;
    GetCommandsFn getCommands;
    CommandNumberFn commandNumber;
    CommandEnabledFn commandEnabled;
} media;

static dispatch_queue_t queue;
static NSDictionary *lastSent;
static NSString *lastArtworkKey;
static BOOL publishPending;

static NSString *const prefix = @"kMRMediaRemoteNowPlayingInfo";

static void writeLine(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    NSMutableData *line = [json mutableCopy];
    [line appendBytes:"\n" length:1];
    const char *bytes = line.bytes;
    size_t left = line.length;
    while (left > 0) {
        ssize_t written = write(STDOUT_FILENO, bytes, left);
        if (written <= 0) exit(0); // Nobody is listening any more.
        bytes += written;
        left -= (size_t)written;
    }
}

/// Artwork can be several megabytes. The island never shows more than 74 points of it.
static NSString *smallArtwork(NSData *data) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize : @256,
    });
    CFRelease(source);
    if (!image) return nil;
    NSMutableData *output = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData(
        (__bridge CFMutableDataRef)output, (__bridge CFStringRef)UTTypeJPEG.identifier, 1, NULL);
    CGImageDestinationAddImage(destination, image, (__bridge CFDictionaryRef)@{
        (id)kCGImageDestinationLossyCompressionQuality : @0.85
    });
    BOOL ok = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    CGImageRelease(image);
    return ok ? [output base64EncodedStringWithOptions:0] : nil;
}

/// Identifies a picture by all of its bytes. NSData's own hash only reads the first few,
/// which are the same in many images.
static NSString *fingerprint(NSData *data) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *text = [NSMutableString string];
    for (int i = 0; i < 8; i++) [text appendFormat:@"%02x", digest[i]];
    return text;
}

static id valueOf(id object, NSString *key) {
    return [object respondsToSelector:NSSelectorFromString(key)] ? [object valueForKey:key] : nil;
}

static void publish(void) {
    __block NSDictionary *info;
    __block BOOL isPlaying = NO;
    __block id client;
    __block NSArray *commands;
    dispatch_group_t group = dispatch_group_create();
    dispatch_group_enter(group);
    media.getInfo(queue, ^(NSDictionary *result) { info = [result copy]; dispatch_group_leave(group); });
    dispatch_group_enter(group);
    media.getIsPlaying(queue, ^(BOOL result) { isPlaying = result; dispatch_group_leave(group); });
    if (media.getClient) {
        dispatch_group_enter(group);
        media.getClient(queue, ^(id result) { client = result; dispatch_group_leave(group); });
    }
    if (media.getCommands && media.commandNumber && media.commandEnabled) {
        dispatch_group_enter(group);
        media.getCommands(queue, ^(NSArray *result) { commands = result; dispatch_group_leave(group); });
    }
    dispatch_group_notify(group, queue, ^{
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        NSDictionary<NSString *, NSString *> *fields = @{
            @"title" : @"Title", @"artist" : @"Artist", @"album" : @"Album", @"duration" : @"Duration",
            @"elapsed" : @"ElapsedTime", @"rate" : @"PlaybackRate", @"mediaType" : @"MediaType",
            @"shuffle" : @"ShuffleMode", @"repeat" : @"RepeatMode", @"explicit" : @"IsExplicitTrack",
            @"live" : @"IsAlwaysLive", @"transition" : @"IsInTransition", @"liked" : @"IsLiked",
            @"advertisement" : @"IsAdvertisement", @"prohibitsSkip" : @"ProhibitsSkip",
            @"skipForward" : @"SupportsFastForward15Seconds", @"skipBack" : @"SupportsRewind15Seconds",
            @"identifier" : @"ContentItemIdentifier",
        };
        [fields enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *key, BOOL *stop) {
            id value = info[[prefix stringByAppendingString:key]];
            if ([value isKindOfClass:NSNumber.class]) {
                // JSON has no infinity, which live streams report as their duration.
                double number = [value doubleValue];
                if (isfinite(number)) out[name] = value; else if ([name isEqual:@"duration"]) out[@"live"] = @YES;
            } else if ([value isKindOfClass:NSString.class]) {
                out[name] = value;
            }
        }];
        NSDate *stamp = info[[prefix stringByAppendingString:@"Timestamp"]];
        if ([stamp isKindOfClass:NSDate.class]) out[@"timestamp"] = @(stamp.timeIntervalSince1970);
        out[@"playing"] = @(isPlaying);
        NSString *bundle = valueOf(client, @"bundleIdentifier");
        NSString *parent = valueOf(client, @"parentApplicationBundleIdentifier");
        if (bundle) out[@"bundle"] = bundle;
        if (parent) out[@"parent"] = parent;

        NSData *artwork = info[[prefix stringByAppendingString:@"ArtworkData"]];
        BOOL hasArtwork = [artwork isKindOfClass:NSData.class] && artwork.length > 0;
        NSString *artworkKey = hasArtwork ? fingerprint(artwork) : @"";
        out[@"artworkKey"] = artworkKey;
        NSMutableArray *enabled = [NSMutableArray array];
        for (id command in commands) if (media.commandEnabled(command)) [enabled addObject:@(media.commandNumber(command))];
        [enabled sortUsingSelector:@selector(compare:)];
        if (commands) out[@"commands"] = enabled;
        if ([out isEqual:lastSent]) return;
        lastSent = [out copy];

        // Send the picture only when it changes.
        if (hasArtwork && ![artworkKey isEqual:lastArtworkKey]) {
            NSString *encoded = smallArtwork(artwork);
            if (encoded) out[@"artwork"] = encoded;
        }
        // Players often drop the picture for a moment between two updates of the same track.
        if (hasArtwork) lastArtworkKey = artworkKey;
        writeLine(out);
    });
}

/// One change causes several notifications, so wait a moment and send once.
static void schedulePublish(void) {
    if (publishPending) return;
    publishPending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC), queue, ^{
        publishPending = NO;
        publish();
    });
}

static void run(NSString *line) {
    NSArray<NSString *> *parts = [line componentsSeparatedByString:@" "];
    NSString *name = parts.firstObject;
    double value = parts.count > 1 ? parts[1].doubleValue : 0;
    // MediaRemote's command numbers.
    NSDictionary<NSString *, NSNumber *> *commands = @{
        @"play" : @0, @"pause" : @1, @"toggle" : @2, @"next" : @4, @"previous" : @5,
        @"back15" : @12, @"forward15" : @13,
    };
    if (commands[name]) media.sendCommand(commands[name].intValue, nil);
    else if ([name isEqual:@"seek"] && media.setElapsed) media.setElapsed(value);
    else if ([name isEqual:@"shuffle"] && media.setShuffle) media.setShuffle((int)value);
    else if ([name isEqual:@"repeat"] && media.setRepeat) media.setRepeat((int)value);
    else if ([name isEqual:@"refresh"]) { lastSent = nil; lastArtworkKey = nil; schedulePublish(); }
}

static void readCommands(void) {
    static dispatch_source_t source;
    static NSMutableData *buffer;
    buffer = [NSMutableData data];
    source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, queue);
    dispatch_source_set_event_handler(source, ^{
        char bytes[1024];
        ssize_t count = read(STDIN_FILENO, bytes, sizeof bytes);
        if (count <= 0) exit(0); // Perch has gone.
        [buffer appendBytes:bytes length:(NSUInteger)count];
        while (YES) {
            NSRange end = [buffer rangeOfData:[NSData dataWithBytes:"\n" length:1] options:0 range:NSMakeRange(0, buffer.length)];
            if (end.location == NSNotFound) break;
            NSString *line = [[NSString alloc] initWithData:[buffer subdataWithRange:NSMakeRange(0, end.location)] encoding:NSUTF8StringEncoding];
            [buffer replaceBytesInRange:NSMakeRange(0, end.location + 1) withBytes:NULL length:0];
            if (line.length) run(line);
        }
    });
    dispatch_resume(source);
}

__attribute__((visibility("default"))) void perch_now_playing(void *a, void *b) {
    signal(SIGPIPE, SIG_IGN);
    void *library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (library) {
        media.registerForNotifications = (RegisterFn)dlsym(library, "MRMediaRemoteRegisterForNowPlayingNotifications");
        media.getInfo = (GetInfoFn)dlsym(library, "MRMediaRemoteGetNowPlayingInfo");
        media.getIsPlaying = (GetFlagFn)dlsym(library, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        media.getClient = (GetClientFn)dlsym(library, "MRMediaRemoteGetNowPlayingClient");
        media.sendCommand = (SendCommandFn)dlsym(library, "MRMediaRemoteSendCommand");
        media.setElapsed = (SetElapsedFn)dlsym(library, "MRMediaRemoteSetElapsedTime");
        media.setShuffle = (SetModeFn)dlsym(library, "MRMediaRemoteSetShuffleMode");
        media.setRepeat = (SetModeFn)dlsym(library, "MRMediaRemoteSetRepeatMode");
        media.getCommands = (GetCommandsFn)dlsym(library, "MRMediaRemoteGetSupportedCommands");
        media.commandNumber = (CommandNumberFn)dlsym(library, "MRMediaRemoteCommandInfoGetCommand");
        media.commandEnabled = (CommandEnabledFn)dlsym(library, "MRMediaRemoteCommandInfoGetEnabled");
    }
    if (!media.registerForNotifications || !media.getInfo || !media.getIsPlaying || !media.sendCommand) {
        writeLine(@{ @"error" : @"unavailable" });
        exit(2);
    }
    queue = dispatch_queue_create("perch.now-playing", DISPATCH_QUEUE_SERIAL);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *name in @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
        @"kMRMediaRemoteSupportedCommandsDidChangeNotification",
    ]) {
        [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
            dispatch_async(queue, ^{ schedulePublish(); });
        }];
    }
    media.registerForNotifications(queue);
    readCommands();
    dispatch_async(queue, ^{ publish(); });
    CFRunLoopRun();
}
