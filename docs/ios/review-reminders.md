# Speakly iOS · Nhắc ôn trên thiết bị

**Phạm vi:** lời nhắc hằng ngày do người học bật. Không phải thông báo đẩy từ máy chủ, không tính số thẻ đến hạn, không gửi dữ liệu hoặc cần tài khoản. Không dùng APNs, background mode, badge hay âm thanh. Không chứa tên người học, tên bài, số thẻ, tiến độ, bản thu hoặc URL.

## Cách dùng

Trong **Cài đặt → Ôn tập**, chọn giờ địa phương và bật **Nhắc ôn hằng ngày**. Lần đầu bật, iOS có thể hỏi quyền. Nếu từ chối, app vẫn học bình thường. Khi muốn thử lại, mở **Cài đặt thông báo**, cấp quyền rồi trở về Speakly và bật lại. Bấm thông báo để vào **Ôn tập**. Tắt công tắc để gỡ lời nhắc đang chờ và đã hiển thị của mục này. Chế độ Tập trung, Tóm tắt theo lịch hoặc cấu hình hệ thống có thể thay đổi thời điểm hiển thị.

## Tích hợp trong app

SwiftPM tự nhận các tệp mới trong `SpeaklyCore`, `SpeaklyServices`, `SpeaklyFeatures` và `SpeaklyCoreTests`. Không cần thêm dependency hay capability. Bản A dùng kiểm tra cài đặt không nên khởi tạo tính năng này. Ở bản B, gắn delegate ngay khi khởi động và giữ tham chiếu mạnh suốt vòng đời ứng dụng. Nếu đã có delegate thông báo, gộp xử lý thay vì ghi đè.

```swift
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI
import UIKit

@MainActor
final class ReminderAppDelegate: NSObject, UIApplicationDelegate {
    let reminders = ReviewReminderModel(
        store: DeviceReminderStore(), notifications: DeviceReviewNotifications())
    private lazy var taps = ReviewReminderDelegate { [weak self] in
        self?.reminders.receiveReviewTap()
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        taps.install()
        return true
    }
}
```

Trong `SpeaklyApp`, khai báo `@UIApplicationDelegateAdaptor(ReminderAppDelegate.self) private var reminderDelegate`. Đưa **cùng một** `reminderDelegate.reminders` vào cả hai chỗ:

1. Trong Form cài đặt: `ReviewReminderSection(model: reminders, english: language == "en")`.
2. Trên view gốc tồn tại suốt phiên (không gắn vào sheet):

```swift
.reviewReminderLifecycle(
    model: reminders, english: language == "en",
    canOpenReview: model.mode == .idle && !presentingModal
) {
    selectedTab = .review
}
```

Thay `selectedTab`/`presentingModal` bằng router thật, bao gồm trường hợp đang nhập file/ghi âm. Nếu chưa có điểm đến Ôn tập hoạt động, chưa bật công tắc cho người dùng. Không mở bản ghi hoặc tự bật mic khi bấm thông báo. Khi ứng dụng đang ở trước màn hình, giữ hành vi mặc định không chen banner vào buổi học.

## Hợp đồng và nghiệm thu

- Mặc định tắt, đề xuất 19:00. Thời gian là giờ/phút địa phương, không phải thời điểm UTC. Thành phần lặp chỉ có giờ và phút; không cộng 86.400 giây. UTC chỉ dùng để trao đổi giá trị với `DatePicker` trên ngày tham chiếu cố định. Khi đổi múi giờ, đổi ngôn ngữ, mở app hoặc về foreground, đối chiếu lại lịch. Hệ điều hành xử lý giờ không tồn tại hoặc lặp lại vào ngày đổi DST; không hứa chính xác một lần ở giờ bất thường.
- Chỉ xin quyền khi bật trực tiếp. Không cấp quyền, quyền bị thu hồi hoặc chỉ cho phép tạm thời: tắt và gỡ lịch. Không bật lại ngầm sau khi người học chỉnh quyền trong Cài đặt iOS. Không nhập lịch nhắc từ file backup web hay đồng bộ tài khoản.
- Định danh duy nhất `speakly.review.daily.v1`. Chỉ thay lịch của tính năng này. Chỉ báo đã đặt sau khi khớp yêu cầu đang chờ và kiểm tra lại quyền. Giữ lịch ở `speakly.review.reminder.v1` trong vùng tùy chọn của app (manifest hiện có CA92.1). Không lưu trạng thái quyền iOS làm nguồn quyết định.
- Swift Testing: `ReviewReminderTests.swift` dùng fake service và vùng tùy chọn kiểm thử riêng. Chạy trong GitHub Actions cùng gói SpeaklyKit. Xác minh mặc định không hỏi, từ chối/hạn chế, thu hồi, khởi động lại, mất lịch, thay giờ/ngôn ngữ, tắt ngay lúc cấp quyền hoặc ghi lịch, lỗi ghi, dữ liệu hỏng, định tuyến, thay đổi múi giờ và thời điểm đổi DST.
- **Chưa thể nghiệm thu chỉ bằng test giả.** Trên iPhone iOS 17 thật: dùng bản cài mới, từ chối rồi cấp lại, lên lịch sau 2 phút ở chế độ máy bay, đưa app về nền, chạm khi app đang chạy và sau khi thoát. Kiểm tra vào đúng Ôn tập, không ngắt ghi âm, đổi giờ không có hai thông báo, tắt không ảnh hưởng lịch khác. Lặp lại khi đổi VI/EN, múi giờ, cỡ chữ lớn, VoiceOver và chế độ Tập trung. Ghi phiên bản/thiết bị và kết quả; không lưu ảnh chứa dữ liệu cá nhân.

Tham chiếu Apple: [lịch cục bộ](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app), [đăng ký delegate đúng lúc](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/delegate), [thay yêu cầu cùng ID](https://developer.apple.com/documentation/usernotifications/unnotificationrequest/identifier).
