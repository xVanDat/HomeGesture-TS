#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, HGDeviceCategory) {
    HGDeviceCategoryUnsupported = 0,
    HGDeviceCategoryStandardHomeButton = 1, // iPhone X / XS (2436)
    HGDeviceCategoryPlusHomeButton = 2      // iPhone XS Max (2688)
};

@interface HGDeviceSupport : NSObject

+ (NSString *)machineIdentifier;
+ (NSString *)deviceMarketingName;
+ (HGDeviceCategory)deviceCategory;
+ (BOOL)isSupported;
+ (NSInteger)targetSubType;
+ (NSString *)targetProfileDescription;
+ (NSString *)unsupportedReason;

@end

NS_ASSUME_NONNULL_END
