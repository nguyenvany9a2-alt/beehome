# BeeHome – Nền tảng đặt dịch vụ giúp việc nhà

BeeHome là đồ án chuyên ngành của Ý và Hào. Khách hàng có thể xem giá và phạm vi từng dịch vụ, chọn lịch làm việc, theo dõi người nhận đơn và đánh giá sau khi thanh toán. Người giúp việc nộp hồ sơ và cập nhật từng buổi làm. Quản trị viên xét duyệt hồ sơ, thỏa thuận lương và đối soát tiền theo từng đơn.

## Mở BeeHome bằng một lệnh

Trên máy đã cấu hình, mở Terminal của VS Code tại thư mục có `pubspec.yaml` và chạy lệnh sau.

```powershell
node tool/run.cjs
```

Lệnh này khởi động máy chủ nghiệp vụ Node.js ở cổng `8787`, đợi máy chủ đọc được Firestore rồi mở Flutter Web ở cổng `8000`. Trên Windows, trình duyệt mở khi web sẵn sàng. Để xem trong Chrome hoặc Mobile Preview của VS Code trên cùng máy, dùng [http://127.0.0.1:8000](http://127.0.0.1:8000). Nhấn `q` trong Terminal để dừng cả hai tiến trình.

### Thiết lập lần đầu trên Windows

Chuẩn bị Git, Flutter SDK, Node.js **22** kèm npm và Google Cloud CLI. Nhóm đã kiểm thử giao diện với Flutter 3.47.6 và Dart 3.13.5.

1. **Lấy mã và cài thư viện.** Nếu đã có bản sao của nhánh `y`, chạy hai lệnh cài thư viện ngay trong thư mục dự án.

   ```powershell
   git clone --branch y https://github.com/nguyenvany9a2-alt/beehome.git beehome-y
   cd beehome-y
   flutter pub get
   npm --prefix functions ci
   ```

2. **Cấu hình Firebase.** Đặt `firebase.local.json` cạnh `pubspec.yaml`. Có thể sao chép [tệp mẫu](firebase.example.json), giữ `BEE_FIREBASE` là `true` rồi điền cấu hình Web App của nhóm. Dự án hiện dùng `beehome-efadc`, đăng nhập Email/Password và Firestore `(default)`. Xem [hướng dẫn Firebase và Firestore Rules](docs/FIREBASE.md).
3. **Cấu hình tài khoản nhận chuyển khoản.** Lấy `banks.local.json` do nhóm chia sẻ riêng. Đặt tệp cạnh `pubspec.yaml` hoặc giữ ở `..\BeeHome_SauGiuaKy\banks.local.json`. Nếu lưu ở vị trí khác, đặt biến môi trường `BEE_BANK_FILE` trỏ đến tệp. Hai tệp `.local.json` được giữ ngoài Git.
4. **Cho máy chủ truy cập Firestore.** Trên máy phát triển, chạy `gcloud auth application-default login` bằng tài khoản Google có quyền đọc và ghi Firestore của dự án. Nếu máy đã có Application Default Credentials (ADC) còn hiệu lực, có thể dùng lại. Sau đó chạy `node tool/run.cjs`.

## Chức năng theo vai trò

Trang chủ mở bằng ảnh bìa với nút **Khám phá dịch vụ**. Nút bên cạnh là **Đăng nhập** cho khách vãng lai hoặc lối tắt theo vai trò, chẳng hạn **Đơn của tôi** cho khách hàng. Khi cuộn xuống, các khung trong mờ lần lượt hiện ra và chân trang nằm ở cuối. Nhấn logo để quay về trang chủ.

Trên máy tính, người dùng có thể thu gọn hoặc ghim thanh công cụ. Trên điện thoại, các chức năng nằm trong menu. Hồ sơ cá nhân cho phép đổi ảnh đại diện, hình nền, tông màu, cỡ chữ và bật giảm chuyển động.

| Vai trò | Công việc chính |
| --- | --- |
| **Khách hàng** | Tìm dịch vụ không dấu, lọc theo giá hoặc hạng mục và so sánh tối đa 3 dịch vụ. Lưu địa chỉ, chọn ca, mời người giúp việc hoặc đăng đơn cho người phù hợp nhận. Áp dụng mã giảm giá khi đặt, xem thời gian chờ nhận, theo dõi tiến độ, thanh toán và đánh giá đơn đã hoàn thành. |
| **Người giúp việc** | Bổ sung hồ sơ, chọn chuyên môn, khu vực, ca làm và ngày nghỉ. Thương lượng lương, cập nhật trạng thái trống lịch, bận hoặc nghỉ. Nhận việc, cập nhật từng mốc và xem số việc, giờ làm thực tế, đánh giá, lương thỏa thuận và tiền mặt đang giữ. |
| **Quản trị viên** | Quản lý dịch vụ, mã giảm giá, tài khoản và đơn. Xét minh chứng, yêu cầu bổ sung hồ sơ, đề nghị lương và ghi thưởng theo tháng. Xem số đơn theo trạng thái hoặc dịch vụ, giờ làm, đánh giá và tiền chờ đối soát. Gửi thông báo cho toàn hệ thống, theo vai trò hoặc cho một tài khoản. |

Khách hàng và người giúp việc tự chọn vai trò lúc đăng ký. Tài khoản quản trị dùng quyền `role=admin` do nhóm cấp qua Firebase Authentication. Chi tiết phân quyền nằm trong [hợp đồng dữ liệu](docs/CONTRACT.md).

## Từ hồ sơ đến khi hoàn tất một đơn

1. **Xét hồ sơ.** Người giúp việc có thể lưu nháp. Để gửi duyệt, điền họ tên, điện thoại, ngày sinh (`YYYY-MM-DD`), khu vực, địa chỉ hoặc ghim, kinh nghiệm và phần giới thiệu. Chọn chuyên môn, ngày làm, ca làm và xác nhận thỏa thuận. Bốn minh chứng bắt buộc gồm ảnh chân dung, giấy tờ tùy thân, giấy khám sức khỏe và sơ yếu lý lịch. Có thể đính kèm mặt sau giấy tờ và chứng chỉ. Mỗi mục nhận một ảnh JPG, PNG hoặc WebP tối đa 8 MiB trước khi ứng dụng thu nhỏ. Chỉ chủ hồ sơ và quản lý được xem minh chứng. Người giúp việc có thể đề nghị lại mức lương kèm lý do. Sau khi hai bên chốt lương, họ có thể bật **Trống lịch** để nhận đơn mới.
2. **Chọn người và đặt lịch.** Trang **Người giúp việc** hiển thị danh sách và hồ sơ công khai, gồm chuyên môn, kinh nghiệm, số việc, giờ làm đã ghi nhận và đánh giá được khách cho phép chia sẻ. Trang **Bản đồ người giúp việc** hiển thị ghim khu vực đã làm tròn. Khi khách ghim địa chỉ đặt lịch, BeeHome có thể lọc theo chuyên môn, ca làm và bán kính. Khoảng cách hiển thị là ước tính đường thẳng.
3. **Nhận đơn.** Đơn mới có mã dạng `BH-YYYYMMDD-00001`. Người được mời có thể từ chối và chọn lý do để đơn trở về danh sách việc chung. Hạn nhận là **60 phút từ lúc khách tạo đơn**, kể cả khi lời mời bị từ chối. Máy chủ kiểm tra lịch khi nhận, tự hủy đơn còn chờ khi quá hạn và quét bù khi khởi động lại.
4. **Theo dõi buổi làm.** Sau khi nhận đơn, hai bên có thể nhắn tin trong đơn. Người giúp việc vuốt để báo đang di chuyển, đã đến nơi và bắt đầu làm. Có thể chụp ảnh trước khi đánh dấu các hạng mục, sau đó đính kèm ảnh hoàn thành. Giờ thực tế tính từ lúc bắt đầu đến lần đầu báo xong.
5. **Nghiệm thu.** Với đơn mới, người giúp việc đánh dấu đủ các hạng mục rồi vuốt gửi nghiệm thu. Khách có thể kéo thanh so sánh khi đã có cả hai ảnh, yêu cầu làm lại một hạng mục kèm ghi chú hoặc đồng ý để chuyển sang thanh toán. Đơn cũ thiếu danh sách hạng mục chuyển thẳng đến bước thanh toán sau khi làm xong.
6. **Sau buổi làm.** Khách có thể đánh giá và chọn **Đặt lại dịch vụ**. BeeHome gợi ý địa chỉ và thời lượng cũ, tính lại giá theo danh mục hiện tại và yêu cầu chọn ngày giờ mới. Hai bên có thể đọc lại cuộc trò chuyện. Mỗi bên có thể gửi một phản ánh kèm ảnh cho quản lý.

### Mã giảm giá khi đặt lịch

1. Quản trị viên mở **Mã giảm giá → Tạo mã**, nhập tên mã, chọn mức giảm theo phần trăm (1–99%) hoặc số tiền cố định, giá tối thiểu cho một buổi và ngày hết hạn. Dùng biểu tượng sao chép để chia sẻ mã. Công tắc bên cạnh mã cho phép tạm dừng hoặc mở lại khi còn hạn.
2. Khách chọn dịch vụ, địa chỉ, ngày giờ rồi nhập mã ở **Xác nhận lịch đặt → Áp dụng**. Khách có thể bỏ mã trước khi đặt. Mỗi đơn dùng một mã. Với lịch lặp, mỗi buổi được giảm riêng và phải đáp ứng mức tối thiểu. Mã có thể dùng lại đến hết ngày quy định theo giờ Việt Nam, tính tại lúc đặt.
3. Ví dụ, hai buổi giá 200.000đ/buổi cùng áp dụng mã giảm 15% thì mỗi đơn còn 170.000đ, tổng cộng 340.000đ. Mức giảm phần trăm làm tròn xuống đến đồng. Tiền thanh toán sau giảm phải lớn hơn 0đ.
4. Máy chủ tính lại giá từ danh mục, kiểm tra hiệu lực trong giao dịch tạo đơn và lưu mã cùng số tiền giảm. Đơn đã đặt giữ giá đã chốt. QR chuyển khoản, tiền mặt và đối soát dùng số tiền sau giảm.

### Lịch đặt và gợi ý người giúp việc

- Mở **Đơn của tôi** hoặc **Công việc của tôi** để xem đồng hồ đếm ngược. Máy chủ Node.js tính mốc 60 phút từ lúc tạo đơn. Khi hết hạn, máy chủ chặn thao tác nhận việc, hủy đơn còn chờ và gửi thông báo. Nếu tắt máy chủ, lần khởi động kế tiếp sẽ kiểm tra lại các đơn chờ có thời điểm tạo hoặc hạn nhận, kể cả các đơn cũ bị thiếu lịch hủy.

- Ở bước xác nhận, khách có thể đặt một buổi hoặc 2–4 buổi theo tuần hay tháng. Mỗi buổi có mã đơn, hạn nhận 60 phút tính từ lúc đặt và thanh toán riêng. Với lịch hằng tháng, nếu ngày gốc vượt số ngày trong tháng thì chọn ngày cuối tháng đó.
- Sau khi ghim địa chỉ, BeeHome kiểm tra phạm vi, kỹ năng, ca và lịch trống của mọi buổi. Ba gợi ý đầu được xếp theo khoảng cách 30%, đánh giá 25%, chuyên môn 20%, tỷ lệ hoàn thành 15% và kinh nghiệm qua số đơn đã hoàn thành 10%. Người giúp việc cần xác nhận nhận từng đơn.
- **Lịch làm việc** hiển thị các ca đã nhận theo tuần, tháng và khoảng trống trong ngày. Máy chủ kiểm tra trùng giờ khi nhận việc và chỉ cho phép thực hiện một đơn tại một thời điểm.
- Ở **Tổng quan**, quản lý xem tiền đã thanh toán theo tháng hoặc ngày phát sinh, tỷ trọng trạng thái đơn và lượt đặt từng dịch vụ. Chọn **Xem phản ánh** để mở các đơn cần xử lý, tiếp nhận và phản hồi cho người gửi.

| Phương thức | Khách thanh toán | Quản lý đối soát |
| --- | --- | --- |
| **Tiền mặt** | Người giúp việc thu hộ và xác nhận số tiền trên đơn. | Cuối ca, người giúp việc báo đã nộp. Quản lý kiểm đếm rồi xác nhận hoặc trả lại kèm lý do. Trạng thái khách đã trả được ghi riêng với trạng thái bàn giao quỹ. |
| **Chuyển khoản** | Khách chọn BIDV hoặc TPBank, quét VietQR có sẵn số tiền và mã đơn, rồi báo đã chuyển. | Quản lý kiểm tra sao kê, đối chiếu tài khoản nhận, số tiền và mã giao dịch trước khi xác nhận hoàn thành. |

## Trợ lý BeeHome và thông báo

Nhấn biểu tượng ong để mở khung chat ở góc dưới bên phải. Nhấn dấu × hoặc chạm ra ngoài để đóng. Khi mở lại trên cùng thiết bị và trình duyệt, mỗi tài khoản có tối đa 40 lượt hỏi đáp gần nhất. Khách vãng lai dùng lịch sử riêng của trình duyệt. BeeHome lưu văn bản và mã dịch vụ, chỉ ghi nhãn [Ảnh] cho ảnh đính kèm. Nhấn biểu tượng thùng rác để xóa lịch sử. Đổi trình duyệt, địa chỉ web hay xóa dữ liệu trang có thể làm lịch sử trống.

Nhấn biểu tượng ảnh trong trợ lý để chụp hoặc chọn ảnh khu vực cần dọn. Sau khi bạn bấm gửi, Gemini nhận ảnh cùng câu hỏi và danh mục dịch vụ. Tính năng này cần App Check và mô hình hỗ trợ ảnh.

- **Trợ lý hình ong** có thể kéo đến vị trí thuận tay. Trợ lý tra cứu giá, thời lượng và phạm vi từ danh mục đang mở. Với câu hỏi cần tư vấn thêm, BeeHome gọi Gemini qua Firebase AI Logic. Khi Gemini quá tải hoặc hết hạn mức, khách vẫn có thể tra cứu thông tin đã tải và mở thẻ dịch vụ. Khách tự chọn lịch và xác nhận đơn.
- **App Check cho Gemini.** Khi chạy debug ở `127.0.0.1` hoặc `localhost`, đăng ký token của trình duyệt thử nghiệm cho Web App trong Firebase Console. Giữ token trên máy thử nghiệm. Chrome và Mobile Preview có thể dùng hai token khác nhau. Khi triển khai web, cấu hình reCAPTCHA Enterprise bằng `BEE_RECAPTCHA_SITE_KEY`. Xem [hướng dẫn App Check cho môi trường phát triển](https://firebase.google.com/docs/app-check/web/debug-provider).
- **Thông báo.** Chuông trong ứng dụng hiển thị sự kiện của đơn và tin từ quản lý. Để nhận thông báo ngoài tab, cấu hình FCM Web Push, khóa VAPID, service worker, quyền của trình duyệt và trigger gửi tin theo [hướng dẫn Firebase](docs/FIREBASE.md).

## Mã nguồn và kiểm thử

Flutter dùng Firebase Authentication để đăng nhập và đọc dữ liệu theo quyền từ Cloud Firestore. Các thao tác như nhận đơn hay xác nhận thanh toán đi qua API Node.js để máy chủ kiểm tra người thực hiện và trạng thái hiện tại của đơn.

| Thành phần | Vị trí |
| --- | --- |
| Khởi động Flutter, xác thực và điều hướng | [Điểm khởi động](lib/main.dart) · [Màn hình theo vai trò](lib/features/bee_shell.dart) |
| Trang chủ, danh mục và trợ lý | [Trang chủ](lib/features/home/) · [Dịch vụ](lib/features/services/) · [Trợ lý](lib/features/advisor/) |
| Đặt lịch, bản đồ, hồ sơ, thanh toán và thống kê | [Đặt lịch](lib/features/booking/) · [Các màn hình nghiệp vụ](lib/features/operations/) |
| Máy chủ Node.js dùng Firebase Admin SDK và Cloud Firestore | [Máy chủ HTTP và xử lý nghiệp vụ](functions/operations/) · [Quy tắc Firestore](firestore.rules) |

Chạy các lệnh từ thư mục gốc. `flutter test` dùng dữ liệu kiểm thử. Lệnh cuối cần Firebase CLI và Java để kiểm tra Auth, Firestore Rules và nghiệp vụ trên Emulator với project `demo-beehome-dec`.

```powershell
flutter analyze
flutter test
firebase emulators:exec --only auth,firestore --project demo-beehome-dec "node --test --test-concurrency=1 functions/test/callables.test.cjs functions/test/operations.test.cjs functions/test/workflow.emulator.cjs"
```

Để chạy trên tên miền thật, triển khai API Node ở địa chỉ HTTPS và đặt `BEE_WEB_ORIGINS` theo tên miền giao diện. Ví dụ dưới đây dùng `api.example.com` làm địa chỉ minh họa. Thay bằng API của nhóm trước khi build. Flutter tạo các tệp web trong `build/web/`.

```powershell
flutter build web --release --dart-define-from-file=firebase.local.json --dart-define=BEE_API_BASE=https://api.example.com
```

## Khi chạy giao diện nhưng thao tác bị lỗi

| Dấu hiệu | Cách kiểm tra |
| --- | --- |
| Web mở được nhưng gửi hồ sơ hoặc đặt lịch báo lỗi kết nối | Mở [trạng thái API](http://127.0.0.1:8787/health). Khi máy chủ sẵn sàng, kết quả có `ready` bằng `true` và `project` đúng với cấu hình Flutter. Lệnh `flutter run -d web-server` chỉ khởi động phần giao diện. |
| Cổng `8000` hoặc `8787` đang được dùng | Kiểm tra phiên BeeHome đã mở. Nếu cần khởi động lại, nhấn `q` trong Terminal của phiên cũ rồi chạy lại lệnh ở đầu trang. |
| Danh mục trống | Kiểm tra `FIREBASE_PROJECT_ID` và dịch vụ đang mở trong Firestore. Quản trị viên có thể thêm hoặc mở lại dịch vụ trong **Quản lý dịch vụ**. |

Với hồ sơ đã duyệt theo bản cũ, người giúp việc có thể hoàn tất đơn đang làm và cần bổ sung hồ sơ, chốt lương để nhận đơn mới. Xem [kịch bản nghiệm thu ba vai trò và dữ liệu cũ](docs/SAU_GIUA_KY.md) và [phạm vi kiểm thử](docs/VERIFICATION.md).
