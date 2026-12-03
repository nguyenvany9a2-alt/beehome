# Luồng dữ liệu BeeHome

Firebase Authentication cung cấp UID. Khách vãng lai xem dịch vụ đang mở. Sau khi đăng nhập, ứng dụng nạp hồ sơ theo UID rồi đăng ký luồng cập nhật theo vai trò.

| Dữ liệu | Thao tác của ứng dụng |
|---|---|
| `services/{id}` | Quản trị viên quản lý danh mục. Trang chủ và cửa hàng công khai lọc theo `active == true`. |
| `users/{uid}` | Đăng ký tạo hồ sơ khách hoặc người giúp việc. Vai trò quản trị cần custom claim `role=admin` và tài khoản hoạt động. Chỉnh giao diện lưu vào `appearance`. Ảnh chọn từ thiết bị được thu nhỏ thành PNG 112 × 112 và lưu trong `avatarUrl`. Ảnh HTTPS cũ vẫn hiển thị. |
| `worker_profiles/{uid}` | Thông tin nghề nghiệp công khai đã duyệt, hiện diện và ghim khu vực làm tròn. Hồ sơ đủ điều kiện nhận đơn dùng `version=2`. |
| `worker_applications/{uid}` | Hồ sơ xác minh riêng. Các collection con `files` và `negotiations` lưu giấy tờ và lịch sử thỏa thuận. Hai phía xác nhận trước khi người lao động mở trạng thái trống lịch. |
| `addresses/{id}` | Địa chỉ và ghim của khách. Giao dịch cập nhật chỉ mục riêng `users/{uid}/settings/addressBook` để duy trì một địa chỉ mặc định. |
| `orders/{id}` | Dịch vụ, giá, địa chỉ, lịch, phương thức thanh toán và dấu thời gian từng bước. Khách chỉ xem đơn của mình, người giúp việc xem đơn đã nhận. |
| `job_offers`, `worker_invitations/{uid}/offers`, `offer_expiries` | Việc mở, thư mời riêng và hàng chờ hết hạn. Thư mời từ chối được chuyển sang việc mở, giữ nguyên hạn. Tin mời không chứa địa chỉ nhà hoặc điện thoại khách. |
| `order_sequences`, `order_requests` | Cấp mã theo ngày Việt Nam và nhận biết lần gửi lại của cùng yêu cầu. Dùng transaction. |
| `order_proofs` | Ảnh hoàn tất công việc. Chỉ khách và người giúp việc của đơn, hoặc quản lý, có thể mở qua API. |
| `payments` | Mỗi đơn có một chứng từ. Thu tiền mặt, nộp về quỹ và xác minh chuyển khoản là các bước có người chịu trách nhiệm riêng. |
| `worker_bonuses`, `admin_broadcasts` | Khoản thưởng và yêu cầu phân phối thông báo. Ghi bằng quyền quản trị. |
| `reviews`, `rating_totals`, `public_reviews` | Một đánh giá cho mỗi đơn đã hoàn thành. Bản công khai bỏ định danh khách, chỉ được tạo khi khách đồng ý chia sẻ. |
| `notifications/{id}` | Sự kiện của đơn và thông báo theo đối tượng nhận. Người nhận có thể đánh dấu đã đọc. |

## Vòng đời

Đơn mới đi qua `pending → accepted → enroute → arrived → working → awaitingPayment → completed`. Khách có thể hủy ở bước chờ, hoặc hệ thống chuyển sang `cancelled` khi hết hạn. Máy chủ đóng dấu thời gian và kiểm tra lại phiên, quyền, giá/địa chỉ, ca làm và tính trùng trước khi ghi. Quy trình của hồ sơ đi qua `draft → submitted → offered → approved`, hoặc qua `changes` để bổ sung, `countered` để thương lượng.

Các collection mới chỉ được ghi bởi máy chủ nghiệp vụ. Ứng dụng vẫn dùng Firestore Rules cho các luồng xem trực tiếp, địa chỉ, danh mục, tùy chỉnh và hoàn tất đơn cũ đã nhận. Xem [hướng dẫn chạy và nghiệm thu](SAU_GIUA_KY.md).
