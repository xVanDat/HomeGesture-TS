#import "HGDeviceSupport.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

@implementation HGDeviceSupport

+ (NSDictionary<NSString *, NSString *> *)plusModelNames {
    static NSDictionary<NSString *, NSString *> *map;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"iPhone7,1":  @"iPhone 6 Plus",
            @"iPhone8,2":  @"iPhone 6s Plus",
            @"iPhone9,2":  @"iPhone 7 Plus",
            @"iPhone9,4":  @"iPhone 7 Plus",
            @"iPhone10,2": @"iPhone 8 Plus",
            @"iPhone10,5": @"iPhone 8 Plus"
        };
    });
    return map;
}

+ (NSDictionary<NSString *, NSString *> *)standardModelNames {
    static NSDictionary<NSString *, NSString *> *map;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"iPhone7,2":  @"iPhone 6",
            @"iPhone8,1":  @"iPhone 6s",
            @"iPhone8,4":  @"iPhone SE (1st gen)",
            @"iPhone9,1":  @"iPhone 7",
            @"iPhone9,3":  @"iPhone 7",
            @"iPhone10,1": @"iPhone 8",
            @"iPhone10,4": @"iPhone 8",
            @"iPhone12,8": @"iPhone SE (2nd gen)",
            @"iPhone14,6": @"iPhone SE (3rd gen)"
        };
    });
    return map;
}

+ (NSString *)machineIdentifier {
    struct utsname systemInfo;
    uname(&systemInfo);
    return [NSString stringWithCString:systemInfo.machine encoding:NSUTF8StringEncoding] ?: @"Unknown";
}

+ (NSString *)deviceMarketingName {
    NSString *machine = [self machineIdentifier];
    NSString *plusName = [self plusModelNames][machine];
    if (plusName) return plusName;

    NSString *stdName = [self standardModelNames][machine];
    if (stdName) return stdName;

    return [UIDevice currentDevice].model ?: machine;
}

+ (HGDeviceCategory)deviceCategory {
    NSString *machine = [self machineIdentifier];
    if ([self plusModelNames][machine] != nil) {
        return HGDeviceCategoryPlusHomeButton;
    }
    if ([self standardModelNames][machine] != nil) {
        return HGDeviceCategoryStandardHomeButton;
    }
    return HGDeviceCategoryUnsupported;
}

+ (BOOL)isSupported {
    return [self deviceCategory] != HGDeviceCategoryUnsupported;
}

+ (NSInteger)targetSubType {
    switch ([self deviceCategory]) {
        case HGDeviceCategoryPlusHomeButton:
            return 2688; // iPhone XS Max
        case HGDeviceCategoryStandardHomeButton:
            return 2436; // iPhone X / XS
        case HGDeviceCategoryUnsupported:
        default:
            return 0;
    }
}

+ (NSString *)targetProfileDescription {
    switch ([self deviceCategory]) {
        case HGDeviceCategoryPlusHomeButton:
            return @"iPhone XS Max (2688)";
        case HGDeviceCategoryStandardHomeButton:
            return @"iPhone X / XS (2436)";
        case HGDeviceCategoryUnsupported:
        default:
            return @"Không hỗ trợ";
    }
}

+ (NSString *)unsupportedReason {
    NSString *machine = [self machineIdentifier];
    if ([machine hasPrefix:@"iPad"]) {
        return @"iPad không hỗ trợ thay đổi cử chỉ kiểu iPhone.";
    }
    if ([machine hasPrefix:@"iPhone"]) {
        return @"Thiết bị này là dòng iPhone đời mới đã có sẵn Home Gesture nên bị khóa để tránh lỗi giao diện.";
    }
    return @"Thiết bị không nằm trong danh sách iPhone có nút Home được hỗ trợ.";
}

@end
