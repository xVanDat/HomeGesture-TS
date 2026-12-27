#import "HGRootBridge.h"
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t * __restrict, uid_t, uint32_t);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t * __restrict, uid_t);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t * __restrict, uid_t);

@implementation HGHelperResult
@end

@implementation HGSystemStatus
@end

@implementation HGRootBridge

+ (NSString *)helperPath {
    return [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"homegesturehelper"];
}

static NSString *readAllFromFD(int fd) {
    NSMutableData *data = [NSMutableData data];
    char buffer[1024];
    ssize_t bytesRead = 0;
    while ((bytesRead = read(fd, buffer, sizeof(buffer))) > 0) {
        [data appendBytes:buffer length:(NSUInteger)bytesRead];
    }
    NSString *str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    return [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (HGHelperResult *)runHelperWithArguments:(NSArray<NSString *> *)args {
    HGHelperResult *result = [[HGHelperResult alloc] init];
    result.exitCode = -1;
    result.stdoutString = @"";
    result.stderrString = @"";

    NSString *path = [self helperPath];
    if (![[NSFileManager defaultManager] isExecutableFileAtPath:path]) {
        result.stderrString = [NSString stringWithFormat:@"Không tìm thấy helper tại %@", path];
        return result;
    }

    int outPipe[2];
    int errPipe[2];
    if (pipe(outPipe) != 0) {
        result.stderrString = @"pipe(stdout) failed";
        return result;
    }
    if (pipe(errPipe) != 0) {
        close(outPipe[0]);
        close(outPipe[1]);
        result.stderrString = @"pipe(stderr) failed";
        return result;
    }

    NSMutableArray<NSString *> *fullArgs = [NSMutableArray arrayWithObject:path.lastPathComponent];
    if (args) [fullArgs addObjectsFromArray:args];

    NSUInteger argCount = fullArgs.count;
    char **argv = (char **)calloc(argCount + 1, sizeof(char *));
    for (NSUInteger i = 0; i < argCount; i++) {
        argv[i] = strdup([fullArgs[i] UTF8String]);
    }
    argv[argCount] = NULL;

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_addclose(&actions, outPipe[0]);
    posix_spawn_file_actions_addclose(&actions, errPipe[0]);
    posix_spawn_file_actions_adddup2(&actions, outPipe[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&actions, errPipe[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&actions, outPipe[1]);
    posix_spawn_file_actions_addclose(&actions, errPipe[1]);

    pid_t pid = 0;
    int spawnErr = posix_spawn(&pid, [path fileSystemRepresentation], &actions, &attr, argv, NULL);

    posix_spawn_file_actions_destroy(&actions);
    posix_spawnattr_destroy(&attr);
    for (NSUInteger i = 0; i < argCount; i++) {
        free(argv[i]);
    }
    free(argv);

    close(outPipe[1]);
    close(errPipe[1]);

    if (spawnErr != 0) {
        close(outPipe[0]);
        close(errPipe[0]);
        result.exitCode = spawnErr;
        result.stderrString = [NSString stringWithFormat:@"posix_spawn thất bại (mã %d): %s. Hãy đảm bảo app được cài qua TrollStore.", spawnErr, strerror(spawnErr)];
        return result;
    }

    result.stdoutString = readAllFromFD(outPipe[0]);
    result.stderrString = readAllFromFD(errPipe[0]);
    close(outPipe[0]);
    close(errPipe[0]);

    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR) {
            result.exitCode = -222;
            return result;
        }
    }

    if (WIFEXITED(status)) {
        result.exitCode = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        result.exitCode = 128 + WTERMSIG(status);
    } else {
        result.exitCode = -1;
    }

    return result;
}

+ (HGSystemStatus *)fetchSystemStatus {
    HGSystemStatus *status = [[HGSystemStatus alloc] init];
    status.currentSubType = -1;
    status.originalSubType = -1;
    status.backupDate = @"";
    status.backupOSVersion = @"";

    HGHelperResult *res = [self runHelperWithArguments:@[@"status"]];
    if (res.exitCode != 0) {
        status.rootAvailable = NO;
        status.errorMessage = res.stderrString.length > 0 ? res.stderrString : @"Không thể chạy Root Helper";
        return status;
    }

    NSData *jsonData = [res.stdoutString dataUsingEncoding:NSUTF8StringEncoding];
    if (!jsonData) {
        status.rootAvailable = NO;
        status.errorMessage = @"Phản hồi từ helper không hợp lệ";
        return status;
    }

    NSError *err = nil;
    NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:&err];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        status.rootAvailable = NO;
        status.errorMessage = err.localizedDescription ?: @"Không đọc được JSON trạng thái";
        return status;
    }

    status.rootAvailable = ([dict[@"uid"] integerValue] == 0);
    status.readable = [dict[@"readable"] boolValue];
    status.currentSubType = [dict[@"currentSubType"] integerValue];
    status.hasBackup = [dict[@"hasBackup"] boolValue];
    status.backupValid = [dict[@"backupValid"] boolValue];
    status.originalSubType = [dict[@"originalSubType"] integerValue];
    status.backupDate = [dict[@"backupDate"] isKindOfClass:[NSString class]] ? dict[@"backupDate"] : @"";
    status.backupOSVersion = [dict[@"backupOSVersion"] isKindOfClass:[NSString class]] ? dict[@"backupOSVersion"] : @"";
    return status;
}

+ (NSError *)errorFromResult:(HGHelperResult *)res fallback:(NSString *)fallback {
    NSString *msg = res.stderrString.length > 0 ? res.stderrString : fallback;
    return [NSError errorWithDomain:@"HGRootBridge"
                               code:res.exitCode
                           userInfo:@{NSLocalizedDescriptionKey: msg}];
}

+ (BOOL)createBackupWithResultMessage:(NSString **)outMessage error:(NSError **)outError {
    HGHelperResult *res = [self runHelperWithArguments:@[@"backup"]];
    if (res.exitCode == 0) {
        if (outMessage) {
            if ([res.stdoutString isEqualToString:@"already_exists"]) {
                *outMessage = @"Bản backup gốc đã tồn tại và vẫn nguyên vẹn (không ghi đè).";
            } else {
                *outMessage = @"Đã tạo bản backup gốc thành công.";
            }
        }
        return YES;
    }
    if (outError) *outError = [self errorFromResult:res fallback:@"Tạo backup thất bại"];
    return NO;
}

+ (BOOL)enableSubType:(NSInteger)subType error:(NSError **)outError {
    NSString *arg = [NSString stringWithFormat:@"%ld", (long)subType];
    HGHelperResult *res = [self runHelperWithArguments:@[@"enable", arg]];
    if (res.exitCode == 0) {
        return YES;
    }
    if (outError) *outError = [self errorFromResult:res fallback:@"Không thể áp dụng Home Gesture"];
    return NO;
}

+ (BOOL)restoreOriginalWithError:(NSError **)outError {
    HGHelperResult *res = [self runHelperWithArguments:@[@"restore"]];
    if (res.exitCode == 0) {
        return YES;
    }
    if (outError) *outError = [self errorFromResult:res fallback:@"Không thể khôi phục bản gốc"];
    return NO;
}

+ (BOOL)respringWithError:(NSError **)outError {
    HGHelperResult *res = [self runHelperWithArguments:@[@"respring"]];
    if (res.exitCode == 0) {
        return YES;
    }
    if (outError) *outError = [self errorFromResult:res fallback:@"Không thể Respring"];
    return NO;
}

@end
