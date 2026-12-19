"""BlueSteps editorial posts, published explicitly with the Da Nang catalog."""

import hashlib
import io
import secrets
from pathlib import Path
from uuid import NAMESPACE_URL, UUID, uuid5

from PIL import Image
from sqlalchemy import Connection, text

from .security import passwords

POSTS = (
    (
        "lo-thuy-tinh",
        "Tái sử dụng",
        "dn-no-waste-to-go",
        "Lọ thủy tinh dư trong bếp có thể dùng làm gì?\n\n"
        "Một chiếc lọ miệng rộng rất tiện để đựng trà hay cắm vài nhánh bạc hà. "
        "Nếu còn dư, bạn có thể mang lọ nguyên vẹn đến No Waste To Go ở số 02 Mỹ An 19. "
        "Tiệm rửa lại lọ để dành cho những người đến mua hàng mà quên mang theo hộp.\n\n"
        "Trước khi đi, hãy tráng sạch lọ, để khô và bóc nhãn nếu có thể.",
    ),
    (
        "thiet-bi-cu",
        "Rác điện tử",
        "samsung-thanh-khe",
        "Dọn ngăn kéo điện thoại cũ ở Thanh Khê\n\n"
        "Còn giữ chiếc điện thoại Samsung đã lâu không dùng? Hãy ghi lại tên máy và gọi 1800 588 889 "
        "để hỏi điểm 114 Hoàng Hoa Thám có nhận mẫu đó không. "
        "Trước khi bàn giao, nhớ sao lưu dữ liệu cần giữ, tháo SIM và xóa thông tin cá nhân.",
    ),
    (
        "nhua-va-lon",
        "Phân loại rác",
        "dn-tram-xanh-tieu-la",
        "Tách chai nhựa ngay sau buổi đi biển\n\n"
        "Cất riêng chai rỗng và lon nhôm trong túi mang về. Nếu có cả vỏ hộp sữa, "
        "hãy rửa sạch và phơi khô từng hộp trước khi gom lại.\n\n"
        "Ở Hòa Cường, Trạm Xanh nằm tại K129/80 Tiểu La. Nhớ xem lịch và danh sách vật liệu "
        "trạm nhận trong đợt tới trước khi mang đi.",
    ),
    (
        "bien-ha-khe",
        "Bảo vệ biển",
        None,
        "Đi dạo bên biển Nguyễn Tất Thành, bạn thường mang theo gì?\n\n"
        "Ở ngày hội Giữ xanh biển Đà Nẵng tại công viên biển Hà Khê, người tham gia từng đổi "
        "vật liệu tái chế lấy cây xanh. Bạn cũng có thể bắt đầu từ một việc đơn giản trong lần đi biển tới. "
        "Mang theo bình nước và một túi nhỏ để gom lại bao bì của mình trước khi rời bãi biển.\n\n"
        "Ảnh minh họa hoạt động dọn rác.",
    ),
)


def editorial_id(key: str) -> UUID:
    return uuid5(NAMESPACE_URL, f"bluesteps:editorial:danang:{key}")


def publish_posts(conn: Connection, images: Path) -> None:
    # Public posts require an active author. No verified email, login, session or staff role.
    author = editorial_id("author")
    conn.execute(
        text("""insert into app_private.users(id,email_normalized,password_hash,status)
        values (:author,'danang@editorial.bluesteps.invalid',:hash,'active') on conflict(id) do nothing"""),
        {"author": author, "hash": passwords.hash(secrets.token_urlsafe(48))},
    )
    conn.execute(
        text("""insert into app_private.profiles(user_id,display_name,country_code,bio)
        values (:author,'BlueSteps Đà Nẵng','VN','Gợi ý phân loại, tái sử dụng và bảo vệ biển ở Đà Nẵng.')
        on conflict(user_id) do nothing"""),
        {"author": author},
    )
    for index, (key, topic, point, body) in enumerate(POSTS):
        post = editorial_id(f"post:{key}")
        # A rerun must never reopen a hidden/deleted post or replace its attachments.
        inserted = conn.execute(
            text("""insert into app_private.posts(id,user_id,body,visibility,topic,place,created_at)
            values (:id,:author,:body,'public',:topic,
              coalesce((select jsonb_build_object('name',name,'address',address,'pointId',id)
                from app_private.collection_points where code=:code and published and not synthetic),
                '{"name":"Đà Nẵng"}'::jsonb),
              now() - :position * interval '1 second') on conflict(id) do nothing returning id"""),
            {"id": post, "author": author, "body": body, "topic": topic, "code": point, "position": index},
        ).scalar_one_or_none()
        if inserted is None:
            continue
        data = (images / f"{key}.jpg").read_bytes()
        with Image.open(io.BytesIO(data)) as image:
            if image.format != "JPEG":
                raise ValueError(f"Expected a JPEG for {key}")
            width, height = image.size
            image.verify()
        asset = editorial_id(f"image:mobile:{key}")
        conn.execute(
            text("""insert into app_private.media_assets
            (id,user_id,client_upload_id,kind,file_name,mime_type,expected_size,size,sha256,
             width,height,content,completed_at)
            values (:id,:author,:id,'image',:name,:mime,:size,:size,:sha,:width,:height,:data,now())"""),
            {
                "id": asset,
                "author": author,
                "name": f"{key}.jpg",
                "mime": "image/jpeg",
                "size": len(data),
                "sha": hashlib.sha256(data).hexdigest(),
                "width": width,
                "height": height,
                "data": data,
            },
        )
        conn.execute(
            text("insert into app_private.post_media(post_id,asset_id,position) values (:post,:asset,0)"),
            {"post": post, "asset": asset},
        )
