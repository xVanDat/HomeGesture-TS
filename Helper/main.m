#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <signal.h>
#import <unistd.h>
#import <errno.h>

static NSString * const kMGDirectoryPath = @"/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches";
static NSString * const kMGPlistPath     = @"/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist";
static NSString * const kMGTempPath      = @"/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist.hg.tmp";

static NSString * const kBackupDirPath   = @"/private/var/mobile/HomeGestureTS";
static NSString * const kBackupOrigPath  = @"/private/var/mobile/HomeGestureTS/com.apple.MobileGestalt.plist.orig";
static NSString * const kBackupMetaPath  = @"/private/var/mobile/HomeGestureTS/backup_meta.plist";

static NSString * const kMGCacheExtraKey = @"CacheExtra";
static NSString * const kMGObfuscatedKey = @"oPeik/9e8lQWMszEjbPzng";
static NSString * const kMGSubTypeKey    = @"ArtworkDeviceSubType";

static void printErr(NSString *msg) {
    fprintf(stderr, "%s\n", [msg UTF8String]);
}

static void printOut(NSString *msg) {
    fprintf(stdout, "%s\n", [msg UTF8String]);
}

static NSString *sha256HexForData(NSData *data) {
    if (!data) return @"";
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, hash);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", hash[i]];
    }
    return hex;
}

static NSMutableDictionary *readMutablePlistAtPath(NSString *path, NSError **outError) {
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:outError];
    if (!data) return nil;
    id obj = [NSPropertyListSerialization propertyListWithData:data
                                                       options:NSPropertyListMutableContainersAndLeaves
                                                        format:NULL
                                                         error:outError];
    if (![obj isKindOfClass:[NSMutableDictionary class]]) {
        if (outError && !*outError) {
            *outError = [NSError errorWithDomain:@"HomeGestureHelper"
                                            code:100
                                        userInfo:@{NSLocalizedDescriptionKey: @"Root plist is not a dictionary"}];
        }
        return nil;
    }
    return (NSMutableDictionary *)obj;
}

static NSNumber *extractSubTypeFromPlist(NSDictionary *plist) {
    if (![plist isKindOfClass:[NSDictionary class]]) return nil;
    id cacheExtra = plist[kMGCacheExtraKey];
    if (![cacheExtra isKindOfClass:[NSDictionary class]]) return nil;
    id artwork = cacheExtra[kMGObfuscatedKey];
    if (![artwork isKindOfClass:[NSDictionary class]]) return nil;
    id subType = artwork[kMGSubTypeKey];
    if ([subType isKindOfClass:[NSNumber class]]) {
        return (NSNumber *)subType;
    }
    return nil;
}

static BOOL atomicWriteMobileGestaltData(NSData *binaryData, NSError **outError) {
    if (!binaryData || binaryData.length == 0) {
        if (outError) {
            *outError = [NSError errorWithDomain:@"HomeGestureHelper"
                                            code:101
                                        userInfo:@{NSLocalizedDescriptionKey: @"Empty plist data"}];
        }
        return NO;
    }

    // Verify serialized data parses cleanly before touching disk
    NSError *verifyErr = nil;
    id parsed = [NSPropertyListSerialization propertyListWithData:binaryData
                                                          options:NSPropertyListImmutable
                                                           format:NULL
                                                            error:&verifyErr];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        if (outError) {
            *outError = verifyErr ?: [NSError errorWithDomain:@"HomeGestureHelper"
                                                         code:102
                                                     userInfo:@{NSLocalizedDescriptionKey: @"Serialized plist verification failed"}];
        }
        return NO;
    }

    if (![binaryData writeToFile:kMGTempPath options:0 error:outError]) {
        return NO;
    }

    // Match system ownership (root:wheel) and permissions (0644)
    chmod([kMGTempPath fileSystemRepresentation], 0644);
    chown([kMGTempPath fileSystemRepresentation], 0, 0);

    if (rename([kMGTempPath fileSystemRepresentation], [kMGPlistPath fileSystemRepresentation]) != 0) {
        int errCode = errno;
        unlink([kMGTempPath fileSystemRepresentation]);
        if (outError) {
            *outError = [NSError errorWithDomain:NSPOSIXErrorDomain
                                            code:errCode
                                        userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"rename() failed: %s", strerror(errCode)]}];
        }
        return NO;
    }

    chmod([kMGPlistPath fileSystemRepresentation], 0644);
    chown([kMGPlistPath fileSystemRepresentation], 0, 0);
    return YES;
}

static int performBackup(BOOL *outAlreadyExisted) {
    if (outAlreadyExisted) *outAlreadyExisted = NO;
    NSFileManager *fm = [NSFileManager defaultManager];

    if (![fm fileExistsAtPath:kBackupDirPath]) {
        NSError *dirErr = nil;
        if (![fm createDirectoryAtPath:kBackupDirPath withIntermediateDirectories:YES attributes:nil error:&dirErr]) {
            printErr([NSString stringWithFormat:@"Failed to create backup dir: %@", dirErr.localizedDescription]);
            return 2;
        }
        chmod([kBackupDirPath fileSystemRepresentation], 0755);
        chown([kBackupDirPath fileSystemRepresentation], 501, 501);
    }

    if ([fm fileExistsAtPath:kBackupOrigPath]) {
        NSError *checkErr = nil;
        NSMutableDictionary *existing = readMutablePlistAtPath(kBackupOrigPath, &checkErr);
        if (existing) {
            if (outAlreadyExisted) *outAlreadyExisted = YES;
            return 0;
        }
        printErr([NSString stringWithFormat:@"Existing backup file is corrupted: %@", checkErr.localizedDescription]);
        return 3;
    }

    NSError *readErr = nil;
    NSData *rawData = [NSData dataWithContentsOfFile:kMGPlistPath options:0 error:&readErr];
    if (!rawData || rawData.length == 0) {
        printErr([NSString stringWithFormat:@"Failed to read MobileGestalt plist: %@", readErr.localizedDescription]);
        return 4;
    }

    NSError *parseErr = nil;
    id parsed = [NSPropertyListSerialization propertyListWithData:rawData
                                                          options:NSPropertyListImmutable
                                                           format:NULL
                                                            error:&parseErr];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        printErr([NSString stringWithFormat:@"MobileGestalt plist invalid: %@", parseErr.localizedDescription]);
        return 5;
    }

    NSError *writeErr = nil;
    if (![rawData writeToFile:kBackupOrigPath options:NSDataWritingAtomic error:&writeErr]) {
        printErr([NSString stringWithFormat:@"Failed to write backup file: %@", writeErr.localizedDescription]);
        return 6;
    }
    chmod([kBackupOrigPath fileSystemRepresentation], 0644);
    chown([kBackupOrigPath fileSystemRepresentation], 501, 501);

    NSNumber *origSubType = extractSubTypeFromPlist((NSDictionary *)parsed);
    NSISO8601DateFormatter *fmt = [[NSISO8601DateFormatter alloc] init];
    NSString *dateStr = [fmt stringFromDate:[NSDate date]] ?: @"";

    NSOperatingSystemVersion osVer = [[NSProcessInfo processInfo] operatingSystemVersion];
    NSString *osVersionStr = [NSString stringWithFormat:@"%ld.%ld.%ld",
                              (long)osVer.majorVersion, (long)osVer.minorVersion, (long)osVer.patchVersion];

    NSDictionary *meta = @{
        @"originalSubType": origSubType ?: @(-1),
        @"originalKeyExisted": @(origSubType != nil),
        @"backupDate": dateStr,
        @"backupOSVersion": osVersionStr,
        @"sha256": sha256HexForData(rawData)
    };
    [meta writeToFile:kBackupMetaPath atomically:YES];
    chmod([kBackupMetaPath fileSystemRepresentation], 0644);
    chown([kBackupMetaPath fileSystemRepresentation], 501, 501);

    return 0;
}

static int performEnable(NSInteger targetSubType) {
    if (targetSubType != 2436 && targetSubType != 2688) {
        printErr([NSString stringWithFormat:@"Unsupported target SubType: %ld (only 2436 or 2688 allowed)", (long)targetSubType]);
        return 10;
    }

    // Always ensure original backup exists first
    int bRet = performBackup(NULL);
    if (bRet != 0) {
        return bRet;
    }

    NSError *err = nil;
    NSMutableDictionary *plist = readMutablePlistAtPath(kMGPlistPath, &err);
    if (!plist) {
        printErr([NSString stringWithFormat:@"Failed to read MobileGestalt plist: %@", err.localizedDescription]);
        return 11;
    }

    NSMutableDictionary *cacheExtra = plist[kMGCacheExtraKey];
    if (![cacheExtra isKindOfClass:[NSMutableDictionary class]]) {
        cacheExtra = [cacheExtra isKindOfClass:[NSDictionary class]]
            ? [cacheExtra mutableCopy]
            : [NSMutableDictionary dictionary];
        plist[kMGCacheExtraKey] = cacheExtra;
    }

    NSMutableDictionary *artwork = cacheExtra[kMGObfuscatedKey];
    if (![artwork isKindOfClass:[NSMutableDictionary class]]) {
        artwork = [artwork isKindOfClass:[NSDictionary class]]
            ? [artwork mutableCopy]
            : [NSMutableDictionary dictionary];
        cacheExtra[kMGObfuscatedKey] = artwork;
    }

    artwork[kMGSubTypeKey] = @(targetSubType);

    NSData *binaryData = [NSPropertyListSerialization dataWithPropertyList:plist
                                                                    format:NSPropertyListBinaryFormat_v1_0
                                                                   options:0
                                                                     error:&err];
    if (!binaryData) {
        printErr([NSString stringWithFormat:@"Failed to serialize binary plist: %@", err.localizedDescription]);
        return 12;
    }

    // Double check serialized value
    NSDictionary *verifyPlist = [NSPropertyListSerialization propertyListWithData:binaryData
                                                                          options:NSPropertyListImmutable
                                                                           format:NULL
                                                                            error:&err];
    NSNumber *verifiedSubType = extractSubTypeFromPlist(verifyPlist);
    if (!verifiedSubType || verifiedSubType.integerValue != targetSubType) {
        printErr(@"Verification failed: ArtworkDeviceSubType mismatch after serialization");
        return 13;
    }

    if (!atomicWriteMobileGestaltData(binaryData, &err)) {
        printErr([NSString stringWithFormat:@"Failed to write MobileGestalt plist: %@", err.localizedDescription]);
        return 14;
    }

    printOut(@"ok");
    return 0;
}

static int performRestore(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;

    if ([fm fileExistsAtPath:kBackupOrigPath]) {
        NSData *origData = [NSData dataWithContentsOfFile:kBackupOrigPath options:0 error:&err];
        if (!origData || origData.length == 0) {
            printErr([NSString stringWithFormat:@"Failed to read backup file: %@", err.localizedDescription]);
            return 20;
        }

        // Verify SHA-256 if available in metadata
        NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:kBackupMetaPath];
        NSString *expectedHash = meta[@"sha256"];
        if (expectedHash.length > 0) {
            NSString *actualHash = sha256HexForData(origData);
            if (![expectedHash isEqualToString:actualHash]) {
                printErr(@"Backup integrity check failed (SHA-256 mismatch)");
                return 21;
            }
        }

        if (!atomicWriteMobileGestaltData(origData, &err)) {
            printErr([NSString stringWithFormat:@"Failed to restore original plist: %@", err.localizedDescription]);
            return 22;
        }

        printOut(@"restored_orig");
        return 0;
    }

    // Fallback: restore originalSubType from metadata if raw backup missing
    NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:kBackupMetaPath];
    NSNumber *origSubType = meta[@"originalSubType"];
    if ([origSubType isKindOfClass:[NSNumber class]] && origSubType.integerValue > 0) {
        NSMutableDictionary *plist = readMutablePlistAtPath(kMGPlistPath, &err);
        if (!plist) {
            printErr([NSString stringWithFormat:@"Failed to read MobileGestalt plist: %@", err.localizedDescription]);
            return 23;
        }
        NSMutableDictionary *cacheExtra = plist[kMGCacheExtraKey];
        NSMutableDictionary *artwork = cacheExtra[kMGObfuscatedKey];
        if ([artwork isKindOfClass:[NSMutableDictionary class]]) {
            artwork[kMGSubTypeKey] = origSubType;
            NSData *binaryData = [NSPropertyListSerialization dataWithPropertyList:plist
                                                                            format:NSPropertyListBinaryFormat_v1_0
                                                                           options:0
                                                                             error:&err];
            if (binaryData && atomicWriteMobileGestaltData(binaryData, &err)) {
                printOut(@"restored_meta");
                return 0;
            }
        }
    }

    printErr(@"No valid backup found to restore");
    return 24;
}

static int performStatus(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    NSMutableDictionary *plist = readMutablePlistAtPath(kMGPlistPath, &err);
    NSNumber *currentSubType = extractSubTypeFromPlist(plist);

    BOOL hasBackup = [fm fileExistsAtPath:kBackupOrigPath];
    BOOL backupValid = NO;
    if (hasBackup) {
        NSError *bErr = nil;
        backupValid = (readMutablePlistAtPath(kBackupOrigPath, &bErr) != nil);
    }

    NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:kBackupMetaPath] ?: @{};
    NSNumber *origSubType = [meta[@"originalSubType"] isKindOfClass:[NSNumber class]] ? meta[@"originalSubType"] : @(-1);
    NSString *backupDate = [meta[@"backupDate"] isKindOfClass:[NSString class]] ? meta[@"backupDate"] : @"";
    NSString *backupOS = [meta[@"backupOSVersion"] isKindOfClass:[NSString class]] ? meta[@"backupOSVersion"] : @"";

    NSDictionary *result = @{
        @"uid": @(geteuid()),
        @"readable": @(plist != nil),
        @"currentSubType": currentSubType ?: @(-1),
        @"hasBackup": @(hasBackup),
        @"backupValid": @(backupValid),
        @"originalSubType": origSubType,
        @"backupDate": backupDate,
        @"backupOSVersion": backupOS
    };

    NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:nil];
    NSString *jsonStr = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    printOut(jsonStr ?: @"{}");
    return 0;
}

static void killProcessByName(NSString *targetName) {
    int maxArgSize = 0;
    size_t argSizeLen = sizeof(maxArgSize);
    if (sysctl((int[]){CTL_KERN, KERN_ARGMAX}, 2, &maxArgSize, &argSizeLen, NULL, 0) == -1 || maxArgSize <= 0) {
        maxArgSize = 4096;
    }

    int mib[3] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL};
    size_t length = 0;
    if (sysctl(mib, 3, NULL, &length, NULL, 0) < 0 || length == 0) return;

    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(length);
    if (!procs) return;

    if (sysctl(mib, 3, procs, &length, NULL, 0) < 0) {
        free(procs);
        return;
    }

    int count = (int)(length / sizeof(struct kinfo_proc));
    char *argBuf = (char *)malloc((size_t)maxArgSize);
    if (!argBuf) {
        free(procs);
        return;
    }

    for (int i = 0; i < count; i++) {
        pid_t pid = procs[i].kp_proc.p_pid;
        if (pid <= 1) continue;

        size_t bufSize = (size_t)maxArgSize;
        if (sysctl((int[]){CTL_KERN, KERN_PROCARGS2, pid}, 3, argBuf, &bufSize, NULL, 0) == 0 && bufSize > sizeof(int)) {
            NSString *execPath = [NSString stringWithUTF8String:(argBuf + sizeof(int))];
            if ([execPath.lastPathComponent isEqualToString:targetName]) {
                kill(pid, SIGTERM);
            }
        }
    }

    free(argBuf);
    free(procs);
}

static int performRespring(void) {
    killProcessByName(@"backboardd");
    killProcessByName(@"SpringBoard");
    return 0;
}

int main(int argc, char *argv[], char *envp[]) {
    @autoreleasepool {
        if (argc < 2) {
            printErr(@"Usage: homegesturehelper <status|backup|enable <2436|2688>|restore|respring>");
            return 1;
        }

        if (geteuid() != 0) {
            printErr([NSString stringWithFormat:@"Root privileges required (current euid=%d)", geteuid()]);
            return 99;
        }

        NSString *cmd = [NSString stringWithUTF8String:argv[1]];
        if ([cmd isEqualToString:@"status"]) {
            return performStatus();
        } else if ([cmd isEqualToString:@"backup"]) {
            BOOL alreadyExisted = NO;
            int ret = performBackup(&alreadyExisted);
            if (ret == 0) {
                printOut(alreadyExisted ? @"already_exists" : @"created");
            }
            return ret;
        } else if ([cmd isEqualToString:@"enable"]) {
            if (argc < 3) {
                printErr(@"Missing subtype argument (2436 or 2688)");
                return 10;
            }
            NSInteger subtype = [[NSString stringWithUTF8String:argv[2]] integerValue];
            return performEnable(subtype);
        } else if ([cmd isEqualToString:@"restore"]) {
            return performRestore();
        } else if ([cmd isEqualToString:@"respring"]) {
            return performRespring();
        }

        printErr([NSString stringWithFormat:@"Unknown command: %@", cmd]);
        return 1;
    }
}
