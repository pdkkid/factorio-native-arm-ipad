#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <mach-o/dyld.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#import <UIKit/UIKit.h>

typedef int (*MainFunction)(int, char **);
typedef int (*UIKitRunApp)(int, char **, MainFunction, void *);
extern void PrepareMetalCompatibility(id<MTLDevice> device);
extern void InstallTouchControls(void);

// Optional (FPLogUploadURL in Info.plist): POST the previous run's logs, then capture this run's output.
// Lets a device without a USB connection report crashes back to the build machine.
static NSData *CollectLogs(NSString *root) {
    NSMutableData *body=[NSMutableData data];
    for (NSString *name in @[@"probe-stderr.log",@"user/factorio-current.log"]) {
        NSData *log=[NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:name]];
        if (!log) continue;
        [body appendData:[[NSString stringWithFormat:@"\n===== %@ =====\n",name] dataUsingEncoding:NSUTF8StringEncoding]];
        [body appendData:log];
    }
    return body;
}

static void PostLogs(NSString *root, void (^finished)(void)) {
    NSString *url=NSBundle.mainBundle.infoDictionary[@"FPLogUploadURL"];
    NSData *body=url.length ? CollectLogs(root) : nil;
    if (!body.length) { finished(); return; }
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    request.HTTPMethod=@"POST"; request.HTTPBody=body; request.timeoutInterval=10;
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *d,NSURLResponse *r,NSError *e) { finished(); }] resume];
}

static void UploadPreviousLogs(NSString *root) {
    if (!NSBundle.mainBundle.infoDictionary[@"FPLogUploadURL"]) return;
    dispatch_semaphore_t done=dispatch_semaphore_create(0);
    PostLogs(root,^{ dispatch_semaphore_signal(done); });
    dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC));
    // Also report the running session whenever the app leaves the foreground.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        fflush(stderr);
        UIBackgroundTaskIdentifier task=[UIApplication.sharedApplication beginBackgroundTaskWithExpirationHandler:nil];
        PostLogs(root,^{ [UIApplication.sharedApplication endBackgroundTask:task]; });
    }];
    NSString *capture=[root stringByAppendingPathComponent:@"probe-stderr.log"];
    freopen(capture.fileSystemRepresentation,"w",stderr);
    dup2(fileno(stderr),fileno(stdout));
    setvbuf(stdout,NULL,_IOLBF,0);
}

// Keep saves in the app's iCloud Drive folder (Files > iCloud Drive > Factorio > Saves) when iCloud is available.
// user/saves becomes a symlink there; existing local saves are moved in without overwriting anything.
static void UseICloudSaves(NSString *user) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *container=[fm URLForUbiquityContainerIdentifier:nil];
    if (!container) { fprintf(stderr,"FACTORIO_PROBE: iCloud unavailable; saves stay on this device\n"); return; }
    NSString *cloud=[container.path stringByAppendingPathComponent:@"Documents/Saves"];
    NSError *error=nil;
    if (![fm createDirectoryAtPath:cloud withIntermediateDirectories:YES attributes:nil error:&error]) {
        fprintf(stderr,"FACTORIO_PROBE: cannot create iCloud saves folder: %s\n",error.description.UTF8String); return;
    }
    NSString *local=[user stringByAppendingPathComponent:@"saves"];
    NSDictionary *attributes=[fm attributesOfItemAtPath:local error:NULL]; // does not follow symlinks
    if ([attributes.fileType isEqualToString:NSFileTypeSymbolicLink]) {
        [fm removeItemAtPath:local error:NULL]; // recreated below; the container path can change between installs
    } else if (attributes) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:local error:NULL]) {
            NSString *target=[cloud stringByAppendingPathComponent:name];
            if (![fm fileExistsAtPath:target]) [fm moveItemAtPath:[local stringByAppendingPathComponent:name] toPath:target error:NULL];
        }
        // Anything left (name clash or failed move) is kept, never deleted.
        if ([fm contentsOfDirectoryAtPath:local error:NULL].count) {
            NSString *backup=[user stringByAppendingPathComponent:[NSString stringWithFormat:@"saves-local-%ld",(long)NSDate.date.timeIntervalSince1970]];
            if (![fm moveItemAtPath:local toPath:backup error:&error]) {
                fprintf(stderr,"FACTORIO_PROBE: keeping local saves: %s\n",error.description.UTF8String); return;
            }
        } else [fm removeItemAtPath:local error:NULL];
    }
    if (![fm createSymbolicLinkAtPath:local withDestinationPath:cloud error:&error]) {
        fprintf(stderr,"FACTORIO_PROBE: cannot link iCloud saves: %s\n",error.description.UTF8String); return;
    }
    // Saves made on other devices may only exist as ".name.icloud" placeholders until downloaded.
    for (NSString *name in [fm contentsOfDirectoryAtPath:cloud error:NULL]) {
        if (![name hasPrefix:@"."] || ![name hasSuffix:@".icloud"]) continue;
        NSString *real=[name substringWithRange:NSMakeRange(1,name.length-8)];
        [fm startDownloadingUbiquitousItemAtURL:[NSURL fileURLWithPath:[cloud stringByAppendingPathComponent:real]] error:NULL];
    }
    fprintf(stderr,"FACTORIO_PROBE: saves stored in iCloud Drive\n");
}

int ProbeMain(int argc, char **argv) {
    MainFunction original = (MainFunction)((char *)_dyld_get_image_header(0) + ORIGINAL_MAIN_OFFSET);
    bool coreTest=argc==2 && !strcmp(argv[1],"--probe-core");
    bool benchmarkTest=argc==2 && !strcmp(argv[1],"--probe-benchmark");
    if (argc==1 || coreTest || benchmarkTest) {
        @autoreleasepool {
            NSString *root=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Factorio"];
            NSString *user=[root stringByAppendingPathComponent:@"user"];
            NSString *data=[[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"data"];
            NSError *error=nil;
            if (![[NSFileManager defaultManager] createDirectoryAtPath:user withIntermediateDirectories:YES attributes:nil error:&error]) {
                fprintf(stderr,"FACTORIO_PROBE: cannot create data directory: %s\n",error.description.UTF8String); return 1;
            }
            if (argc==1) { UploadPreviousLogs(root); UseICloudSaves(user); }
            NSString *config=[root stringByAppendingPathComponent:@"config.ini"];
            NSString *text=[NSString stringWithFormat:@"[path]\nread-data=%@\nwrite-data=%@\n[general]\ncheck-updates=false\n[graphics]\ntexture-compression-level=low-quality\nhigh-quality-animations=false\ncompress-virtual-atlas=false\ngpu-accelerated-compression=false\ngpu-accelerated-mipmap-compression=false\nvideo-memory-usage=low\nmax-sprite-loading-threads=2\n",data,user];
            if ([[NSFileManager defaultManager] fileExistsAtPath:config]) {
                NSString *existing=[NSString stringWithContentsOfFile:config encoding:NSUTF8StringEncoding error:&error];
                if (!existing) { fprintf(stderr,"FACTORIO_PROBE: cannot read config: %s\n",error.description.UTF8String); return 1; }
                NSMutableArray<NSString *> *lines=[[existing componentsSeparatedByString:@"\n"] mutableCopy];
                BOOL inPaths=NO,inGraphics=NO;
                for (NSUInteger i=0;i<lines.count;i++) {
                    NSString *line=[lines[i] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                    if ([line hasPrefix:@"["]) { inPaths=[line isEqualToString:@"[path]"]; inGraphics=[line isEqualToString:@"[graphics]"]; }
                    // Earlier builds wrote uncompressed textures, which exceed iPhone memory with Space Age.
                    if (inGraphics && [line isEqualToString:@"texture-compression-level=none"]) lines[i]=@"texture-compression-level=low-quality";
                    if (inPaths && [line hasPrefix:@"read-data="]) lines[i]=[@"read-data=" stringByAppendingString:data];
                    if (inPaths && [line hasPrefix:@"write-data="]) lines[i]=[@"write-data=" stringByAppendingString:user];
                }
                text=[lines componentsJoinedByString:@"\n"];
            }
            NSRegularExpression *crashSetting=[NSRegularExpression regularExpressionWithPattern:@"(?m)^;?\\s*enable-crash-log-uploading=.*$" options:0 error:NULL];
            if ([crashSetting numberOfMatchesInString:text options:0 range:NSMakeRange(0,text.length)]) {
                text=[crashSetting stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0,text.length) withTemplate:@"enable-crash-log-uploading=false"];
            } else {
                text=[text stringByAppendingString:@"\n[other]\nenable-crash-log-uploading=false\n"];
            }
            if (![text writeToFile:config atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
                fprintf(stderr,"FACTORIO_PROBE: cannot write config: %s\n",error.description.UTF8String); return 1;
            }
            NSMutableArray<NSString *> *arguments=[@[[NSString stringWithUTF8String:argv[0]],@"--config",config] mutableCopy];
            if (coreTest || benchmarkTest) [arguments addObjectsFromArray:@[@"--disable-audio",@"--nogamepad"]];
            if (coreTest) {
                NSString *settings=[root stringByAppendingPathComponent:@"map-gen-settings.json"];
                [@"{\"width\":64,\"height\":64,\"seed\":12345}" writeToFile:settings atomically:YES encoding:NSUTF8StringEncoding error:NULL];
                [arguments addObjectsFromArray:@[@"--create",[user stringByAppendingPathComponent:@"probe-map.zip"],@"--map-gen-settings",settings]];
            } else if (benchmarkTest) {
                [arguments addObjectsFromArray:@[@"--benchmark",[user stringByAppendingPathComponent:@"probe-map.zip"],@"--benchmark-ticks",@"120"]];
            } else {
                [arguments addObjectsFromArray:@[@"--force-metal",@"--graphics-quality",@"medium"]];
            }
            argc=(int)arguments.count;
            char **owned=calloc(argc+1,sizeof(char *));
            for (int i=0;i<argc;i++) owned[i]=strdup(arguments[i].UTF8String);
            argv=owned; // Process-lifetime storage; UIKit and the game retain argv.
        }
    }
    for (int i=1;i<argc;i++) {
        if (!strcmp(argv[i],"--version") || !strcmp(argv[i],"--help") ||
            !strcmp(argv[i],"--create") || !strcmp(argv[i],"--benchmark") ||
            !strcmp(argv[i],"--generate-map-preview")) return original(argc,argv);
    }
    @autoreleasepool {
        NSString *frameworks = [[NSBundle mainBundle] bundlePath];
        NSString *sdl = [frameworks stringByAppendingPathComponent:@"Frameworks/libSDL3.dylib"];
        void *handle = dlopen(sdl.fileSystemRepresentation, RTLD_NOW|RTLD_LOCAL);
        UIKitRunApp run = handle ? (UIKitRunApp)dlsym(handle,"SDL_RunApp") : NULL;
        if (!run) { fprintf(stderr,"FACTORIO_PROBE: SDL UIKit load failed: %s\n",dlerror()); return 1; }
        id<MTLDevice> device=MTLCreateSystemDefaultDevice();
        PrepareMetalCompatibility(device);
        fprintf(stderr,"FACTORIO_PROBE: Metal device=%s mac1=%d apple7=%d apple3=%d\n",
                device.name.UTF8String ?: "none", [device supportsFamily:MTLGPUFamilyMac1],
                [device supportsFamily:MTLGPUFamilyApple7],[device supportsFamily:MTLGPUFamilyApple3]);
        fprintf(stderr,"FACTORIO_PROBE: entering UIKit with original game main\n");
        InstallTouchControls();
        return run(argc,argv,original,NULL);
    }
}
