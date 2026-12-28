#import "MainViewController.h"
#import "HGDeviceSupport.h"
#import "HGRootBridge.h"

typedef NS_ENUM(NSInteger, HGSection) {
    HGSectionDevice = 0,
    HGSectionGesture,
    HGSectionBackup,
    HGSectionSystem,
    HGSectionCount
};

@interface MainViewController ()
@property (nonatomic, strong) HGSystemStatus *status;
@property (nonatomic, assign) BOOL isBusy;
@property (nonatomic, strong) UISwitch *gestureSwitch;
@end

@implementation MainViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"HomeGesture-TS";
    self.navigationController.navigationBar.prefersLargeTitles = YES;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                                                           target:self
                                                                                           action:@selector(refreshStatus)];

    self.gestureSwitch = [[UISwitch alloc] init];
    [self.gestureSwitch addTarget:self action:@selector(gestureSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    [self refreshStatus];
}

- (BOOL)isGestureCurrentlyEnabled {
    if (!self.status || !self.status.readable) return NO;
    NSInteger target = [HGDeviceSupport targetSubType];
    if (target <= 0) return NO;
    return (self.status.currentSubType == target);
}

- (void)refreshStatus {
    self.isBusy = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        HGSystemStatus *st = [HGRootBridge fetchSystemStatus];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.status = st;
            self.isBusy = NO;
            self.gestureSwitch.on = [self isGestureCurrentlyEnabled];
            self.gestureSwitch.enabled = ([HGDeviceSupport isSupported] && st.rootAvailable && st.readable);
            [self.tableView reloadData];
        });
    });
}

#pragma mark - Actions

- (void)gestureSwitchChanged:(UISwitch *)sender {
    if (![HGDeviceSupport isSupported]) {
        [sender setOn:NO animated:YES];
        [self showAlertWithTitle:@"Không hỗ trợ" message:[HGDeviceSupport unsupportedReason]];
        return;
    }

    if (!self.status.rootAvailable) {
        [sender setOn:[self isGestureCurrentlyEnabled] animated:YES];
        [self showAlertWithTitle:@"Thiếu quyền TrollStore" message:@"Ứng dụng cần được cài qua TrollStore để chạy Root Helper."];
        return;
    }

    BOOL wantEnable = sender.isOn;
    if (wantEnable) {
        NSInteger target = [HGDeviceSupport targetSubType];
        NSString *profile = [HGDeviceSupport targetProfileDescription];
        NSString *msg = [NSString stringWithFormat:@"Áp dụng profile %@?\n\nỨng dụng sẽ tự động sao lưu tệp MobileGestalt gốc trước khi thay đổi.", profile];
        [self showConfirmAlertWithTitle:@"Bật Home Gesture"
                                message:msg
                           confirmTitle:@"Áp dụng"
                            destructive:NO
                              onConfirm:^{
            [self executeEnableSubType:target];
        } onCancel:^{
            [sender setOn:NO animated:YES];
        }];
    } else {
        [self showConfirmAlertWithTitle:@"Tắt Home Gesture"
                                message:@"Khôi phục tệp MobileGestalt về bản gốc ban đầu?"
                           confirmTitle:@"Khôi phục"
                            destructive:YES
                              onConfirm:^{
            [self executeRestoreOriginal];
        } onCancel:^{
            [sender setOn:YES animated:YES];
        }];
    }
}

- (void)executeEnableSubType:(NSInteger)subType {
    self.isBusy = YES;
    self.gestureSwitch.enabled = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [HGRootBridge enableSubType:subType error:&err];
        HGSystemStatus *st = [HGRootBridge fetchSystemStatus];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.status = st;
            self.isBusy = NO;
            self.gestureSwitch.on = [self isGestureCurrentlyEnabled];
            self.gestureSwitch.enabled = ([HGDeviceSupport isSupported] && st.rootAvailable && st.readable);
            [self.tableView reloadData];

            if (ok) {
                [self promptRespringWithTitle:@"Đã bật Home Gesture"
                                      message:[NSString stringWithFormat:@"Đã cập nhật ArtworkDeviceSubType thành %ld và lưu bản backup gốc.\n\nHãy Soft Respring để áp dụng (không đóng app nền hay media).", (long)subType]];
            } else {
                [self showAlertWithTitle:@"Áp dụng thất bại"
                                 message:err.localizedDescription ?: @"Không rõ nguyên nhân."];
            }
        });
    });
}

- (void)executeManualBackup {
    self.isBusy = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *msg = nil;
        NSError *err = nil;
        BOOL ok = [HGRootBridge createBackupWithResultMessage:&msg error:&err];
        HGSystemStatus *st = [HGRootBridge fetchSystemStatus];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.status = st;
            self.isBusy = NO;
            [self.tableView reloadData];

            if (ok) {
                [self showAlertWithTitle:@"Backup" message:msg ?: @"Thành công."];
            } else {
                [self showAlertWithTitle:@"Backup thất bại" message:err.localizedDescription ?: @"Không rõ nguyên nhân."];
            }
        });
    });
}

- (void)executeRestoreOriginal {
    self.isBusy = YES;
    self.gestureSwitch.enabled = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [HGRootBridge restoreOriginalWithError:&err];
        HGSystemStatus *st = [HGRootBridge fetchSystemStatus];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.status = st;
            self.isBusy = NO;
            self.gestureSwitch.on = [self isGestureCurrentlyEnabled];
            self.gestureSwitch.enabled = ([HGDeviceSupport isSupported] && st.rootAvailable && st.readable);
            [self.tableView reloadData];

            if (ok) {
                [self promptRespringWithTitle:@"Đã khôi phục bản gốc"
                                      message:@"Tệp com.apple.MobileGestalt.plist gốc đã được khôi phục nguyên vẹn.\n\nHãy Soft Respring để trở về giao diện mặc định (không đóng app nền hay media)."];
            } else {
                [self showAlertWithTitle:@"Khôi phục thất bại"
                                 message:err.localizedDescription ?: @"Không tìm thấy bản backup hợp lệ."];
            }
        });
    });
}

- (void)executeRespring {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [HGRootBridge respringWithError:&err];
        if (!ok) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showAlertWithTitle:@"Soft Respring thất bại" message:err.localizedDescription ?: @"Không thể khởi động lại SpringBoard."];
            });
        }
    });
}

#pragma mark - Alerts

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showConfirmAlertWithTitle:(NSString *)title
                          message:(NSString *)message
                     confirmTitle:(NSString *)confirmTitle
                      destructive:(BOOL)destructive
                        onConfirm:(void (^)(void))onConfirm
                         onCancel:(void (^ _Nullable)(void))onCancel {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        if (onCancel) onCancel();
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:confirmTitle
                                           style:(destructive ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault)
                                         handler:^(UIAlertAction * _Nonnull action) {
        if (onConfirm) onConfirm();
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)promptRespringWithTitle:(NSString *)title message:(NSString *)message {
    [self showConfirmAlertWithTitle:title
                            message:message
                       confirmTitle:@"Soft Respring ngay"
                        destructive:NO
                          onConfirm:^{
        [self executeRespring];
    } onCancel:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return HGSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case HGSectionDevice:  return 4;
        case HGSectionGesture: return 1;
        case HGSectionBackup:  return 3;
        case HGSectionSystem:  return 1;
        default:               return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case HGSectionDevice:  return @"Thiết bị & Quyền hệ thống";
        case HGSectionGesture: return @"Home Gesture";
        case HGSectionBackup:  return @"Backup & Khôi phục";
        case HGSectionSystem:  return @"Hệ thống";
        default:               return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case HGSectionGesture:
            if (![HGDeviceSupport isSupported]) {
                return [HGDeviceSupport unsupportedReason];
            }
            return @"Tất cả iPhone nút Home được hỗ trợ (bao gồm dòng Plus và dòng thường) đều dùng cử chỉ iPhone X/XS (2436). Tự động sao lưu tệp gốc trước khi bật.";
        case HGSectionBackup:
            return @"Bản backup nguyên gốc được lưu tại /var/mobile/HomeGestureTS/com.apple.MobileGestalt.plist.orig và không bao giờ bị ghi đè. Hãy khôi phục bản gốc trước khi cập nhật iOS.";
        default:
            return nil;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == HGSectionDevice) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        if (indexPath.row == 0) {
            cell.textLabel.text = @"Quyền TrollStore";
            if (!self.status) {
                cell.detailTextLabel.text = @"Đang kiểm tra...";
                cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            } else if (self.status.rootAvailable) {
                cell.detailTextLabel.text = @"Root Helper sẵn sàng";
                cell.detailTextLabel.textColor = [UIColor systemGreenColor];
            } else {
                cell.detailTextLabel.text = @"Thiếu quyền Root";
                cell.detailTextLabel.textColor = [UIColor systemRedColor];
            }
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Thiết bị";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ (%@)",
                                         [HGDeviceSupport deviceMarketingName],
                                         [HGDeviceSupport machineIdentifier]];
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Profile cử chỉ";
            cell.detailTextLabel.text = [HGDeviceSupport targetProfileDescription];
            cell.detailTextLabel.textColor = [HGDeviceSupport isSupported] ? [UIColor systemBlueColor] : [UIColor systemRedColor];
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"SubType hiện tại";
            if (!self.status || !self.status.readable) {
                cell.detailTextLabel.text = @"Không đọc được";
            } else if (self.status.originalSubType > 0 && self.status.originalSubType != self.status.currentSubType) {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld (gốc: %ld)",
                                             (long)self.status.currentSubType,
                                             (long)self.status.originalSubType];
            } else {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld (mặc định)", (long)self.status.currentSubType];
            }
        }
        return cell;
    }

    if (indexPath.section == HGSectionGesture) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Bật Home Gesture";
        cell.textLabel.textColor = ([HGDeviceSupport isSupported] && self.status.rootAvailable)
            ? [UIColor labelColor]
            : [UIColor secondaryLabelColor];
        cell.accessoryView = self.gestureSwitch;
        return cell;
    }

    if (indexPath.section == HGSectionBackup) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Trạng thái bản gốc";
            if (self.status.hasBackup && self.status.backupValid) {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"Đã sao lưu (gốc: %ld • iOS %@)",
                                             (long)self.status.originalSubType,
                                             self.status.backupOSVersion.length > 0 ? self.status.backupOSVersion : @"?"];
                cell.detailTextLabel.textColor = [UIColor systemGreenColor];
            } else if (self.status.hasBackup) {
                cell.detailTextLabel.text = @"Tệp backup bị hỏng!";
                cell.detailTextLabel.textColor = [UIColor systemRedColor];
            } else {
                cell.detailTextLabel.text = @"Chưa tạo backup";
                cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            }
            return cell;
        } else if (indexPath.row == 1) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = @"Tạo Backup gốc ngay";
            cell.textLabel.textColor = (self.status.rootAvailable && !self.status.hasBackup)
                ? [UIColor systemBlueColor]
                : [UIColor secondaryLabelColor];
            return cell;
        } else {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = @"Khôi phục bản gốc (Restore Original)";
            cell.textLabel.textColor = (self.status.rootAvailable && self.status.hasBackup)
                ? [UIColor systemRedColor]
                : [UIColor secondaryLabelColor];
            return cell;
        }
    }

    // HGSectionSystem
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text = @"Soft Respring (giữ app nền & media)";
    cell.textLabel.textColor = self.status.rootAvailable ? [UIColor systemBlueColor] : [UIColor secondaryLabelColor];
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.isBusy || !self.status.rootAvailable) return;

    if (indexPath.section == HGSectionBackup) {
        if (indexPath.row == 1) {
            [self executeManualBackup];
        } else if (indexPath.row == 2) {
            if (!self.status.hasBackup) {
                [self showAlertWithTitle:@"Chưa có backup" message:@"Chưa có bản backup gốc để khôi phục."];
                return;
            }
            [self showConfirmAlertWithTitle:@"Khôi phục bản gốc?"
                                    message:@"Thao tác này sẽ ghi đè nguyên tệp com.apple.MobileGestalt.plist.orig về lại hệ thống."
                               confirmTitle:@"Khôi phục"
                                destructive:YES
                                  onConfirm:^{
                [self executeRestoreOriginal];
            } onCancel:nil];
        }
    } else if (indexPath.section == HGSectionSystem && indexPath.row == 0) {
        [self showConfirmAlertWithTitle:@"Soft Respring?"
                                message:@"Khởi động lại SpringBoard để áp dụng Home Gesture mà không đóng các ứng dụng nền hay media đang phát."
                           confirmTitle:@"Soft Respring"
                            destructive:NO
                              onConfirm:^{
            [self executeRespring];
        } onCancel:nil];
    }
}

@end
