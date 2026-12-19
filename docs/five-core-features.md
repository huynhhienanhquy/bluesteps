# Năm chức năng chính của BlueSteps

Tài liệu mô tả luồng triển khai trong repo. Ghi chú ở cuối mỗi mục đối chiếu giao diện hiện tại với vấn đề nêu trong ảnh prototype.

App dùng Expo Router để mở màn hình và các hook `useResource`, `usePages`, `useCommand` để gọi FastAPI. Địa chỉ máy chủ lấy từ `EXPO_PUBLIC_API_URL` khi có cấu hình. Các API `/v1` bên dưới thuộc BlueSteps. [Cấu hình kết nối](../apps/mobile/src/services/api.ts) · [Hook truy vấn](../apps/mobile/src/services/queries.ts) · [Đăng ký router FastAPI](../apps/api/src/bluesteps_api/main.py) · [Đặc tả OpenAPI](../packages/api-client/openapi.json)

## 1. Quét, nhận diện và hướng dẫn phân loại rác

1. Người dùng chụp ảnh hoặc chọn ảnh trong thư viện. App gửi ảnh dạng Base64, ID ảnh và nguồn ảnh đến `POST /v1/scans/recognize`. Khách cũng có thể dùng bước nhận diện.
2. Backend kiểm tra định dạng và kích thước ảnh, chạy mô hình **EfficientNetB0_FastKAN** trên CPU bằng PyTorch, rồi ánh xạ một trong 10 nhãn dự đoán sang mục sổ tay tương ứng. Phản hồi gồm nhãn, độ tin cậy, mục sổ tay nếu tìm thấy và token dự đoán có chữ ký. Ảnh được xử lý trong bộ nhớ.
3. Dưới ngưỡng mặc định 60%, API trả `unrecognized` và app hướng dẫn chụp lại hoặc tra sổ tay. Với kết quả đạt ngưỡng, người dùng có thể xem nhóm rác và các bước xử lý trong màn chi tiết. Nếu cần đăng nhập để xác nhận, app dùng `POST /v1/scans/prediction` để khôi phục dự đoán từ token.
4. Khi người dùng xác nhận đã phân loại, `POST /v1/scans` lưu dự đoán đã xác thực và `POST /v1/sorting-actions` ghi nhận hành động, sau đó áp dụng chính sách thưởng. `GET /v1/scans/{id}` đọc kết quả đã lưu.

| File | Vai trò |
| --- | --- |
| [scan.tsx](../apps/mobile/app/%28tabs%29/scan.tsx), [ScanCapture.tsx](../apps/mobile/src/features/scan/ScanCapture.tsx) | Route tab Quét, chụp và chọn ảnh. |
| [ScanFlowScreen.tsx](../apps/mobile/src/features/scan/ScanFlowScreen.tsx), [ScanViews.tsx](../apps/mobile/src/features/scan/ScanViews.tsx) | Gọi API, chuyển giữa kết quả nhanh và chi tiết, xác nhận phân loại. |
| [scans.py](../apps/api/src/bluesteps_api/scans.py), [waste_inference.py](../apps/api/src/bluesteps_api/waste_inference.py), [waste_model.py](../apps/api/src/bluesteps_api/waste_model.py) | Kiểm tra yêu cầu và token, tiền xử lý ảnh, nạp checkpoint và chạy mô hình tại backend. |
| [member.py](../apps/api/src/bluesteps_api/member.py), [migration nhận diện](../supabase/migrations/202611030023_waste_model_scans.sql) | Ghi nhận phân loại, lưu thông tin dự đoán và cung cấp 10 mục hướng dẫn theo nhóm nhận diện. |

**Đối chiếu prototype.** Kết quả nhanh hiện hiển thị nhãn nhóm do mô hình trả về và độ tin cậy. Phân loại theo sổ tay và các bước xử lý nằm sau nút **Chi tiết**. Mô hình nhận diện nhóm vật liệu, chẳng hạn nhựa, ở mức khái quát hơn tên vật phẩm “Chai nhựa” trong ảnh. [Chi tiết tích hợp mô hình](waste-model-integration.md)

## 2. Tìm điểm thu gom và chỉ đường

| Nhu cầu | API hoặc thư viện | Cách dùng |
| --- | --- | --- |
| Hiển thị bản đồ nền | **MapLibre GL JS**, style **OpenFreeMap Liberty** tại `https://tiles.openfreemap.org/styles/liberty`, dữ liệu nền ghi công OpenStreetMap | App tải style và vẽ lớp điểm thu gom, vị trí và đường đi. Native hiển thị qua WebView, web hiển thị qua iframe. |
| Lấy vị trí thiết bị | **`expo-location`** | App xin quyền vị trí khi đang sử dụng. Màn điều hướng theo dõi vị trí khi chức năng theo dõi được bật. |
| Tìm điểm và lọc theo loại rác | **BlueSteps API** `GET /v1/waste-materials`, `GET /v1/collection-points` và `GET /v1/collection-points/{id}` | App lấy danh sách vật liệu và điểm thu gom. Backend dùng PostgreSQL/PostGIS để lọc theo vật liệu và bán kính, tính khoảng cách khi có tọa độ. |
| Tính đường | **Valhalla API** `POST /route`, do backend gọi | `POST /v1/routes/preview` tính tuyến xem trước, `POST /v1/routes/{id}/plan` tính và lưu phương án cho hành trình. Valhalla trả hình học tuyến, quãng đường, thời gian ước tính và các bước chỉ dẫn. |

Người dùng mở bản đồ hoặc danh sách, tìm theo tên hay địa chỉ, rồi chọn vật liệu điểm phải tiếp nhận. App gửi `material_ids` và `match_mode=all` hoặc `any` để lọc theo tất cả hoặc ít nhất một vật liệu. Các bộ lọc khác gồm đang mở, mở 24 giờ, có nhân viên và còn khả năng tiếp nhận. Nếu người dùng cấp quyền vị trí, app có thể gửi `lat`, `lng` và `radius_m` cho bộ lọc gần đây.

Khi xem đường, người dùng chọn điểm xuất phát, thứ tự các điểm dừng và phương tiện đi bộ, xe đạp, xe máy hoặc ô tô. Backend gửi tọa độ xuất phát và tọa độ điểm dừng tới Valhalla. App vẽ tuyến và hiện các bước chỉ dẫn. Backend đọc `BLUESTEPS_ROUTING_URL`. Khi biến này để trống, môi trường development dùng `https://valhalla1.openstreetmap.de`; các môi trường khác cần cấu hình URL để tính tuyến.

| File | Vai trò |
| --- | --- |
| [CollectionScreens.tsx](../apps/mobile/src/features/collection/CollectionScreens.tsx), [CollectionFilters.tsx](../apps/mobile/src/features/collection/CollectionFilters.tsx) | Màn khám phá, chi tiết điểm và bộ lọc vật liệu. |
| [map-document.ts](../apps/mobile/src/features/collection/map-document.ts), [VectorMap.tsx](../apps/mobile/src/features/collection/VectorMap.tsx), [VectorMap.web.tsx](../apps/mobile/src/features/collection/VectorMap.web.tsx) | Khởi tạo MapLibre, tải bản đồ nền và hiển thị điểm, tuyến trên native/web. |
| [foreground-location.ts](../apps/mobile/src/services/foreground-location.ts), [navigation-location.ts](../apps/mobile/src/services/navigation-location.ts) | Lấy vị trí theo yêu cầu và theo dõi vị trí khi điều hướng. |
| [JourneyPlanner.tsx](../apps/mobile/src/features/collection/JourneyPlanner.tsx), [RouteDirections.tsx](../apps/mobile/src/features/collection/RouteDirections.tsx) | Chọn điểm dừng, xem trước, bắt đầu và theo dõi chỉ dẫn. |
| [catalog.py](../apps/api/src/bluesteps_api/catalog.py), [collection.py](../apps/api/src/bluesteps_api/collection.py), [routing.py](../apps/api/src/bluesteps_api/routing.py), [config.py](../apps/api/src/bluesteps_api/config.py) | Truy vấn điểm bằng PostGIS, xử lý hành trình và gọi Valhalla. |

**Đối chiếu prototype.** Nhãn **Loại rác được tiếp nhận** xuất hiện trong màn **Bộ lọc**. Để tìm nơi nhận pin cũ, người dùng mở màn này và chọn vật liệu tương ứng từ danh mục API.

## 3. Sổ tay rác và tra cứu cách xử lý

1. Người dùng mở sổ tay từ màn quét hoặc đi thẳng tới mục hướng dẫn của kết quả đã nhận diện. Có thể duyệt theo nhóm tái chế, hữu cơ, vô cơ hoặc chọn một loại vật liệu như pin.
2. Màn danh sách tra cứu gọi `GET /v1/waste-items` với `q` và có thể lọc thêm theo `category_key` hoặc `kind`. Màn hướng dẫn theo nhóm và vật liệu lần lượt dùng `GET /v1/handbook/categories/{code}` và `GET /v1/handbook/materials/{code}`.
3. Màn chi tiết gọi `GET /v1/waste-items/{id}/guide`. Backend lấy hướng dẫn của vật phẩm và bổ sung nội dung tham khảo đã công bố khi cần, ưu tiên tài liệu theo vật liệu rồi theo nhóm rác. App hiển thị các bước xử lý, điều nên tránh và nguồn tham khảo theo dữ liệu trả về.
4. Người dùng đã đăng nhập có thể tự xác nhận đã phân loại từ màn hướng dẫn qua `POST /v1/sorting-actions`. Chính sách điểm dùng chung với luồng quét.

| File | Vai trò |
| --- | --- |
| [HandbookScreens.tsx](../apps/mobile/src/features/handbook/HandbookScreens.tsx), [HandbookGuides.tsx](../apps/mobile/src/features/handbook/HandbookGuides.tsx) | Trang sổ tay, tìm vật phẩm, mở hướng dẫn theo nhóm và vật liệu. |
| [WasteGuideScreen.tsx](../apps/mobile/src/features/handbook/WasteGuideScreen.tsx), [ScanViews.tsx](../apps/mobile/src/features/scan/ScanViews.tsx) | Hiển thị chi tiết vật phẩm và nối luồng quét sang sổ tay. |
| [catalog.py](../apps/api/src/bluesteps_api/catalog.py), [handbook.py](../apps/api/src/bluesteps_api/handbook.py), [migration sổ tay](../supabase/migrations/202611020009_handbook_guides.sql) | Truy vấn danh mục, tổng hợp hướng dẫn từ PostgreSQL và khai báo dữ liệu hướng dẫn. |

**Đối chiếu prototype.** Mã hiện tại có ô tìm kiếm ở màn danh sách tra cứu và trang hướng dẫn theo nhóm. Nút **Sổ tay rác** trong chi tiết kết quả quét mở thẳng hướng dẫn vật phẩm nếu kết quả đã có mục tương ứng.

## 4. Điểm xanh, tiến độ và đổi thưởng

1. Khi xác nhận phân loại hoặc nhận điểm hằng ngày qua `POST /v1/me/daily-claims`, backend áp dụng chính sách thưởng. Ví và sổ giao dịch điểm được cập nhật cùng giao dịch ghi nhận. `GET /v1/me/wallet` trả số dư và tổng điểm đã tích lũy. `GET /v1/me/point-transactions` trả lịch sử.
2. App dùng tổng điểm tích lũy và chính sách từ `GET /v1/reward-program` để hiển thị tiến độ trên màn Điểm xanh. Các màn tiến độ cá nhân dùng thêm `GET /v1/me/insights`, `GET /v1/me/targets`, `GET /v1/me/badges` và `GET /v1/me/achievement-summary` cho thống kê, mục tiêu và thành tích.
3. Danh mục và chi tiết quà dùng `GET /v1/rewards` và `GET /v1/rewards/{id}`. Khi xác nhận, app gọi `POST /v1/redemptions` kèm ID quà, số lượng, phiên bản quà và khóa chống xử lý trùng. Backend khóa ví, giữ hàng trong kho, kiểm tra giá và số dư, rồi trừ điểm và tạo phiếu đổi quà trong cùng giao dịch. `GET /v1/redemptions/{id}` đọc phiếu.

| File | Vai trò |
| --- | --- |
| [RewardJourney.tsx](../apps/mobile/src/features/rewards/RewardJourney.tsx), [DailyClaimCard.tsx](../apps/mobile/src/features/rewards/DailyClaimCard.tsx), [RewardHistory.tsx](../apps/mobile/src/features/rewards/RewardHistory.tsx) | Hiển thị số dư, mốc tích lũy, nhận điểm hằng ngày và lịch sử. |
| [RewardCatalog.tsx](../apps/mobile/src/features/rewards/RewardCatalog.tsx), [RewardRedemptionDialog.tsx](../apps/mobile/src/features/rewards/RewardRedemptionDialog.tsx) | Danh mục quà, xác nhận đổi và hiển thị kết quả. |
| [StatisticsScreen.tsx](../apps/mobile/src/features/profile/StatisticsScreen.tsx), [AchievementsScreen.tsx](../apps/mobile/src/features/profile/AchievementsScreen.tsx), [insights.py](../apps/api/src/bluesteps_api/insights.py) | Giao diện và API thống kê, mục tiêu, huy hiệu và thành tích. |
| [catalog.py](../apps/api/src/bluesteps_api/catalog.py), [member.py](../apps/api/src/bluesteps_api/member.py), [loyalty.py](../apps/api/src/bluesteps_api/loyalty.py), [migration chương trình thưởng](../supabase/migrations/202611020003_reward_program.sql) | Danh mục quà, ví, lịch sử, tính điểm, trừ điểm, kho và phiếu đổi quà. |

**Đối chiếu prototype.** Hộp xác nhận hiển thị số dư trước khi đổi và chi phí quà. Hộp **CHÚC MỪNG** hiển thị tên quà và nút mở phiếu. API phiếu trả chi phí và trạng thái, còn số dư sau giao dịch được đọc từ API ví.

## 5. Cộng đồng và đăng bài sống xanh

1. Màn cộng đồng đọc bảng tin qua `GET /v1/posts`. Người dùng đăng nhập có thể mở trình soạn, nhập nội dung, chọn quyền xem, đính kèm ảnh/video và lưu nháp bằng `PUT /v1/me/post-draft`. App dùng `GET /v1/me/post-draft` để mở lại nháp.
2. File đính kèm được tải lên API BlueSteps theo phiên `POST /v1/media-assets`, `PUT /v1/media-assets/{id}/parts/{part}` và `POST /v1/media-assets/{id}/complete`. Bài viết gửi ID các tệp đã tải xong.
3. Nút **Xem trước** mở giao diện dựa trên dữ liệu đang soạn, gồm nội dung, tệp đính kèm và nhãn quyền xem. Khi người dùng chọn đăng, app gọi `POST /v1/posts`. Nếu đang sửa, app gọi `PATCH /v1/posts/{id}`.
4. Backend kiểm tra quyền xem khi đọc bài. Bài công khai có thể xuất hiện cho khách. Bài **Bạn bè** giới hạn cho tác giả và bạn bè đã chấp nhận kết bạn. Bài riêng tư chỉ tác giả xem được. Chặn người dùng được kiểm tra theo cả hai chiều. Các API đọc bài và tải tệp riêng tư dùng chung điều kiện kiểm tra quyền.

| File | Vai trò |
| --- | --- |
| [CommunityScreens.tsx](../apps/mobile/src/features/community/CommunityScreens.tsx), [ComposerScreen.tsx](../apps/mobile/src/features/community/ComposerScreen.tsx), [PostPreview.tsx](../apps/mobile/src/features/community/PostPreview.tsx) | Bảng tin, soạn bài, chọn quyền xem, lưu nháp và mở xem trước. |
| [post-media.ts](../apps/mobile/src/services/post-media.ts), [composer.py](../apps/api/src/bluesteps_api/composer.py), [media.py](../apps/api/src/bluesteps_api/media.py) | Tải tệp theo phần, lưu nháp có phiên bản và xác thực truy cập tệp. |
| [social.py](../apps/api/src/bluesteps_api/social.py), [mobile.py](../apps/api/src/bluesteps_api/mobile.py), [community.py](../apps/api/src/bluesteps_api/community.py) | Đăng, đọc, sửa, lưu hoặc ẩn bài, tương tác và khám phá cộng đồng. |
| [post_access.py](../apps/api/src/bluesteps_api/post_access.py), [friends.py](../apps/api/src/bluesteps_api/friends.py) | Điều kiện quyền xem và trạng thái kết bạn. |

**Đối chiếu prototype.** Bản triển khai hiện tại đã nối nút **Xem trước**. Khi chọn **Bạn bè**, màn xem trước hiển thị nhãn quyền xem từ bản soạn trước khi gửi bài. Backend áp dụng quyền đó sau khi bài được đăng.
