#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface HGHelperResult : NSObject
@property (nonatomic, assign) int exitCode;
@property (nonatomic, copy) NSString *stdoutString;
@property (nonatomic, copy) NSString *stderrString;
@end

@interface HGSystemStatus : NSObject
@property (nonatomic, assign) BOOL rootAvailable;
@property (nonatomic, assign) BOOL readable;
@property (nonatomic, assign) NSInteger currentSubType;
@property (nonatomic, assign) BOOL hasBackup;
@property (nonatomic, assign) BOOL backupValid;
@property (nonatomic, assign) NSInteger originalSubType;
@property (nonatomic, copy) NSString *backupDate;
@property (nonatomic, copy) NSString *backupOSVersion;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@end

@interface HGRootBridge : NSObject

+ (NSString *)helperPath;
+ (HGHelperResult *)runHelperWithArguments:(NSArray<NSString *> *)args;
+ (HGSystemStatus *)fetchSystemStatus;
+ (BOOL)createBackupWithResultMessage:(NSString * _Nullable * _Nullable)outMessage error:(NSError * _Nullable * _Nullable)outError;
+ (BOOL)enableSubType:(NSInteger)subType error:(NSError * _Nullable * _Nullable)outError;
+ (BOOL)restoreOriginalWithError:(NSError * _Nullable * _Nullable)outError;
+ (BOOL)respringWithError:(NSError * _Nullable * _Nullable)outError;

@end

NS_ASSUME_NONNULL_END
