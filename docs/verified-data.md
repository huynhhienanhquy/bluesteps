# Danh mục có nguồn của BlueSteps

Ngày đối chiếu 18/12/2026. Danh mục được lưu trong [verified-catalog.sql](../apps/api/content/verified-catalog.sql).

| Phần ứng dụng | Dữ liệu xuất bản |
| --- | --- |
| Quét và tra cứu | 10 danh mục ứng với các lớp nhận diện, 11 vật phẩm tra cứu cụ thể và 13 hướng dẫn sổ tay |
| Điểm thu gom | 5 điểm tại Đà Nẵng |
| Bài đọc | 5 bài về phân loại rác, ủ hữu cơ, chuyển giao thiết bị, pin và vỏ hộp đồ uống |
| Hoạt động | 3 ngày hội môi trường đã diễn ra và giải chạy tháng 3/2027 tại Đà Nẵng |
| Cộng đồng | 4 bài của BlueSteps Đà Nẵng, mỗi bài có 1 ảnh minh họa từ dự án |
| Quà | Chờ sản phẩm và tồn kho do BlueSteps xác nhận |

## Nguồn

- Phân loại và hướng dẫn xử lý dựa trên [hướng dẫn 9368/BTNMT-KSONMT](https://cdn.thuvienphapluat.vn/uploads/danluatfile/2023/11/08/cong-van-9368-btnmt-kson-2023-ve-phan-loai-chat-thai-ran-sinh-hoat.pdf), [US EPA về vật liệu thông dụng](https://www.epa.gov/recycle/how-do-i-recycle-common-recyclables), [ủ hữu cơ tại nhà](https://www.epa.gov/recycle/composting-home) và [pin đã qua sử dụng](https://www.epa.gov/recycle/used-household-batteries).
- [Samsung Thanh Khê](https://www.samsung.com/vn/support/supportServiceCenter/) nhận thiết bị thuộc chương trình của hãng tại [114 Hoàng Hoa Thám](https://wanderlog.com/place/details/12458025/trung-t%C3%A2m-b%E1%BA%A3o-h%C3%A0nh-samsung-%C4%91%C3%A0-n%E1%BA%B5ng).
- [Trạm Xanh](https://baodanang.vn/ben-bi-lan-toa-loi-song-xanh-3324276.html) nhận vỏ hộp sữa, bìa, nhựa và lon nhôm. Ghim ở [đầu kiệt 129 Tiểu La](https://www.openstreetmap.org/way/375341797), đi tiếp đến số 80.
- [No Waste To Go](https://nowastetogo.com/) nhận lọ sạch để dùng lại. Ghim ở [đầu đường Mỹ An 19](https://www.openstreetmap.org/way/303448726), tìm số 02.
- [H&M](https://www2.hm.com/vi_vn/sustainability-hm/services/rewards.html) nhận quần áo tại [gian hàng L1-08](https://www2.hm.com/en_gb/customer-service/shopping-at-hm/store-locator/vietnam/da-nang/vincom-ngo-quyen/vn0108.html) trong [Vincom Plaza](https://mapcarta.com/W693393717).
- [RE.UNIQLO](https://www.uniqlo.com/vn/vi/special-feature/sustainability/re-uniqlo) nhận trang phục UNIQLO và GU tại [tầng 2](https://danangthanhkhe.aeonmall-vietnam.com/vi) của [AEON MALL Đà Nẵng Thanh Khê](https://mapcarta.com/W1369663882).
- Mốc đường và tòa nhà tham khảo © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Ghim trong trung tâm thương mại chỉ tới tòa nhà.
- [Giữ xanh biển Đà Nẵng](https://thanhdoandanang.org.vn/news/sac-mau-co-so/doan-phuong-thanh-khe-to-chuc-ngay-hoi-moi-truong-giu-xanh-bien-da-nang-502.html), [Hải Vân xanh](https://greenviet.org/tin-tuc/hai-van-lan-toa-loi-song-xanh-thuc-day-kinh-te-tuan-hoan-tu-nhung-hanh-dong-cong-dong/) và [Trường học xanh](https://cadn.com.vn/vinamilk-dong-hanh-cung-ngay-hoi-truong-hoc-xanh-tuan-hoan-rac-thai-tai-da-nang-post362101.html) lưu theo ngày địa phương. Khoảng 00:00–23:59 dùng cho bộ lọc ngày khi nguồn thiếu giờ chính xác.
- [Marathon Quốc tế Đà Nẵng 2027](https://danangfantasticity.com/tin-tuc/danang-international-marathon-2027) diễn ra từ 19 đến 21/03. Người tham gia đăng ký qua [ban tổ chức](https://rundanang.com/en/register/).

## Ảnh bìa

Sau migration `202611030024_catalog_covers.sql`, lệnh xuất bản điền các cột `cover_jpeg` còn trống từ [14 ảnh minh họa](../apps/api/content/covers) của dự án. Thư mục con tương ứng với tên bảng, tên tệp là mã bản ghi kèm đuôi `.jpg`. Ảnh minh họa chủ đề và vật liệu, không dùng làm bằng chứng địa điểm.

API trả đường dẫn tương đối trong `imageUrl` của bài đọc và điểm thu gom, hoặc `details.imageUrl` của sự kiện. App ghép với địa chỉ API hiện tại, kể cả khi chạy qua Expo tunnel. Chỉ bản ghi công khai, không phải dữ liệu thử, mới có thể tải ảnh qua `/v1/covers/{kind}/{id}`. Ảnh của bài cộng đồng vẫn dùng quyền truy cập theo từng bài.

## Xuất bản

Từ thư mục gốc sau khi áp dụng migration, chạy thử trước khi ghi. Thêm `--allow-remote` khi dùng Supabase từ xa.

```powershell
pnpm api:catalog --with-posts --dry-run
pnpm api:catalog --with-posts
```

Bỏ `--with-posts` nếu chỉ cập nhật danh mục. [Các bài cộng đồng](../apps/api/src/bluesteps_api/editorial_posts.py) dùng bản JPEG nhẹ trong `apps/api/content/covers/posts`, lưu trong `media_assets` và liên kết bằng `post_media`. Tác giả biên tập không có email xác minh, quyền quản trị hay mật khẩu dùng để đăng nhập.

Một giao dịch cập nhật danh mục và các bài mới. Mã định danh cố định tránh tạo bản sao và giữ nguyên bài đã chỉnh sửa hoặc ẩn. Sáu điểm cũ ngoài Đà Nẵng và ba sự kiện tại TP.HCM được ngừng công bố theo mã để giữ các liên kết lịch sử.
