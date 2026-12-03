# BeeHome sau giữa kỳ

## Cài và chạy trên máy của Ý hoặc Hào

Bản nâng cấp dựa trên thư mục dự án trong `beehome-y(2).zip`. Giải nén gói bàn giao để có `D:\DACN\BeeHome_SauGiuaKy\ApDung.cmd`. Giữ `banks.local.json` trong thư mục gói, bên ngoài kho Git. File này chứa hai tài khoản nhận chuyển khoản. Giữ cấu hình Flutter `firebase.local.json` sẵn có ở thư mục dự án.

Trong CMD của VS Code, chạy từ bản mã mà nhóm đang làm. Nếu Hào dùng thư mục khác, thay đường dẫn ở dòng đầu. Bộ cài kiểm tra các hunk trước khi áp dụng, không commit hoặc push. Nếu báo mã khác phiên bản, giữ lại thay đổi trên máy và đối chiếu với bản ZIP gốc.

```bat
cd /d D:\DACN\beehome-y
git status --short --branch
call "D:\DACN\BeeHome_SauGiuaKy\ApDung.cmd"
flutter pub get
npm --prefix functions install
```

Dùng Node 22 theo `functions/package.json`. Nếu hai người dùng chung Firebase, nhóm triển khai Rules **một lần** với tài khoản quản lý đúng project. Đây là bước đưa quyền mới vào hiệu lực cho cả nhóm. Cập nhật các máy cùng dùng ứng dụng vì bản cũ tạo đơn trực tiếp sẽ bị Rules mới chặn. Deploy Rules giữ nguyên các tài liệu Firestore đã có.

```bat
firebase deploy --only firestore:rules --project beehome-efadc
```

**Cửa sổ CMD 1** chạy máy chủ nghiệp vụ bằng tài khoản Google được quyền đọc/ghi Firestore của nhóm. Nếu trước đây đã chạy được script nhập dịch vụ bằng Application Default Credentials (ADC), dùng lại phiên đó. Nếu máy chủ báo thiếu thông tin đăng nhập, chạy `gcloud auth application-default login` rồi mở lại. Tài khoản quản lý máy chủ khác với các tài khoản khách/người giúp việc đăng nhập trong app.

```bat
cd /d D:\DACN\beehome-y
call "D:\DACN\BeeHome_SauGiuaKy\ChayMayChu.cmd"
```

Khi CMD hiện `BeeHome · beehome-efadc · port 8787 · 2 tài khoản nhận`, máy chủ đã đọc được Firestore. Có thể mở `http://127.0.0.1:8787/health` để kiểm tra. Câu lệnh gốc là `node functions\operations\server.cjs --project=beehome-efadc --banks="D:\DACN\BeeHome_SauGiuaKy\banks.local.json"`.

**Cửa sổ CMD 2** mở web.

```bat
cd /d D:\DACN\beehome-y
call "D:\DACN\BeeHome_SauGiuaKy\ChayWeb.cmd"
```

Mở **http://127.0.0.1:8000** ở Chrome hoặc trong Mobile Preview của VS Code. Cùng một máy có thể chạy hai phiên độc lập bằng hai hồ sơ trình duyệt. Lệnh Flutter của bộ chạy là `flutter run -d web-server --web-hostname=127.0.0.1 --web-port=8000 --dart-define-from-file=firebase.local.json --dart-define=BEE_API_BASE=http://127.0.0.1:8787`. Dùng đúng host và cổng sẽ khớp danh sách origin của API. Hào có thể chạy hai cửa sổ tương tự trên máy mình với các file cấu hình được nhóm chia sẻ riêng. Mỗi máy kết nối cùng Firebase project.

## Dữ liệu và cách chọn hạ tầng

Firebase của nhóm vẫn giữ tài khoản, đơn, danh mục và dữ liệu mới trong Firestore. Phần chạy trên máy chủ xác thực ID token và quyền người dùng trước khi xử lý hồ sơ, lịch, đơn và thanh toán. Lưu từng ảnh xác minh vào tài liệu riêng dạng byte, tối đa 700 KiB sau khi ứng dụng thu nhỏ. Giấy tờ do người quản lý kiểm tra thủ công. Chỉ chủ hồ sơ và quản lý đọc được ảnh qua API. Chọn ảnh có chữ rõ rồi dùng nút xem ở từng giấy tờ.

Cách chạy trên phù hợp nhóm đang giữ Spark. Khi tắt hết các máy chủ BeeHome, ứng dụng không thể gửi thao tác nghiệp vụ đến API. Lần khởi động tiếp theo quét bù các đơn quá hạn. Khi dịch vụ đang chạy, máy chủ kiểm tra quyền nhận ngay ở mốc 60 phút và quét hàng chờ mỗi 30 giây để ghi trạng thái và thông báo. Nếu triển khai web cho người dùng bên ngoài, đặt máy chủ Node ở một địa chỉ HTTPS hoạt động liên tục, cấu hình ADC ở môi trường đó, `BEE_BANK_FILE` trỏ tới file tài khoản riêng và `BEE_WEB_ORIGINS` chứa tên miền giao diện. Có thể cấu hình cổng bằng `PORT` và địa chỉ lắng nghe bằng `BEE_BIND` ở sau reverse proxy HTTPS. Khi build Flutter Web, truyền `--dart-define=BEE_API_BASE=https://<ten-mien-api-cua-nhom>` cùng cấu hình Firebase của nhóm. Firebase Hosting riêng lẻ chỉ phục vụ phần web tĩnh ở phương án chạy này.

## Luồng để nghiệm thu

| Tài khoản | Thao tác trong BeeHome | Dấu hiệu đúng |
|---|---|---|
| Người giúp việc mới | Đăng ký → Hồ sơ nghề nghiệp. Điền họ tên, điện thoại, ngày sinh, địa chỉ hoặc ghim, khu vực, kinh nghiệm, giới thiệu. Chọn chuyên môn hoặc tất cả. Nhập ngày làm, các khung giờ trong ngày, ngày nghỉ, bán kính và thỏa thuận. Tải chân dung, giấy tùy thân, giấy khám sức khỏe, sơ yếu lý lịch. Có thể thêm mặt sau giấy tùy thân và chứng chỉ. | Lưu nháp để làm tiếp. Chỉ khi đủ các mục cần thiết và nhấn gửi thì hồ sơ xuất hiện trong hàng chờ của quản lý. Giữa hai ca là giờ nghỉ. |
| Quản lý và người giúp việc | Quản lý mở hồ sơ, xem từng ảnh, trả về để bổ sung hoặc gửi đề nghị lương tháng. Người giúp việc mở lại trạng thái, đồng ý hoặc đề nghị mức khác kèm lý do. | Hai bên xem được lịch sử. Sau khi đồng ý, người giúp việc chọn **Trống lịch** để mở nhận việc. Quản lý có thể xem thống kê người này rồi ghi thưởng theo tháng kèm lý do. |
| Khách hàng | Tạo địa chỉ chi tiết hoặc ghim vị trí, chọn dịch vụ và lịch. Có thể bỏ qua người cụ thể, hoặc mở bản đồ chọn người trống có chuyên môn phù hợp với ca/phạm vi. | Bản đồ công khai chỉ ghim khu vực đã làm tròn. Khoảng cách là ước tính đường thẳng. Hồ sơ công khai có kinh nghiệm, số việc, giờ thực tế đã ghi nhận và các đánh giá khách cho phép chia sẻ. |
| Người giúp việc | Vuốt nhận thư mời hoặc chọn lý do từ chối. Sau khi từ chối, đơn về danh sách chung. | Đơn có một người nhận. Hạn 60 phút tính từ lúc **tạo đơn**. Lời mời bị từ chối vẫn giữ hạn ban đầu. Trong lúc có việc đang thực hiện, cùng tài khoản không thể nhận thêm. |
| Hai phía theo dõi đơn | Người nhận vuốt lần lượt bắt đầu đi, đã đến nơi, bắt đầu làm và hoàn tất công việc. Có thể chụp hoặc chọn ảnh hoàn thành. | Khách thấy dấu tích và thời điểm trên cùng đơn. Giờ thực tế tính từ “Bắt đầu làm” đến “Hoàn tất công việc”. Hành trình hiển thị tiến độ do người làm xác nhận. |
| Tiền mặt | Người giúp việc thu đúng số tiền và xác nhận. Cuối ca, chọn báo đã nộp lại theo từng đơn. Quản lý kiểm đếm và xác nhận hoặc trả lại kèm lý do. | Khách đã trả xong và người giúp việc đã nộp về quỹ là hai trạng thái riêng. Mục thống kê cho thấy tiền còn giữ và tiền chờ đối soát. |
| Chuyển khoản | Khách chọn BIDV hoặc TPBank khi đặt. Đến bước thanh toán, mở VietQR có sẵn số tiền và mã đơn. Khách chuyển và báo đã chuyển. | Quản lý đối chiếu số tiền, tài khoản nhận và nhập mã giao dịch từ sao kê. Ghi nhận đã trả sau khi khớp, hoặc trả về kèm lý do. Mỗi giao dịch ngân hàng chỉ được dùng cho một đơn trong cùng tài khoản nhận. |
| Quản lý | Xem số đơn theo trạng thái/dịch vụ, khách và người giúp việc, số tiền thu và đối soát, giờ làm, tổng lương đang hiệu lực, thưởng và đánh giá. Tạo thông báo cho toàn hệ thống, khách, người giúp việc hoặc một tài khoản. | Chuông trong ứng dụng cập nhật theo người nhận. Tin nhóm được máy chủ gửi theo lô. Báo cáo hiển thị tổng theo dữ liệu hiện có, có thể lọc tháng. |
| Trợ lý | Kéo biểu tượng ong sang một góc trống, nhấn để mở trợ lý. Nhấn biểu tượng bản đồ trên thanh đầu khi đã đăng nhập để xem phân bố. | Trợ lý giữ luồng tra cứu dịch vụ của bản gốc. Các câu cần Gemini vẫn phụ thuộc kết nối và cấu hình Firebase AI/App Check của nhóm. |

## Dữ liệu của bản cũ

Các thuê bao Auth, dịch vụ và mã đơn cũ tiếp tục dùng được. Người đã được duyệt theo bản cũ hoàn tất đơn đã nhận rồi bổ sung hồ sơ, chốt lương trước khi nhận đơn mới. Đơn mới dùng dạng `BH-YYYYMMDD-00001` với số thứ tự theo ngày Việt Nam; ở hai máy gửi cùng lúc máy chủ cấp hai số khác nhau. Quy tắc tự hủy 60 phút và đối soát mới áp dụng cho đơn mới. Đơn cũ chưa có mốc bắt đầu/kết thúc được ghi là thiếu số liệu; lương đang thỏa thuận không phải chứng từ trả lương. Bản nâng cấp không công khai hồi tố các nhận xét riêng tư đã lưu.

## Kiểm thử lại bằng dữ liệu giả lập

```bat
flutter analyze
flutter test
firebase emulators:exec --only auth,firestore --project demo-beehome-dec "node --test --test-concurrency=1 functions/test/callables.test.cjs functions/test/operations.test.cjs functions/test/workflow.emulator.cjs"
```

Nếu không có danh mục ở máy thử, xem lại `FIREBASE_PROJECT_ID` trước. Không cần chạy lại công cụ nhập tám dịch vụ nếu chúng đã có trên project của nhóm.
