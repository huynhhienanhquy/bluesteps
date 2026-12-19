"""Vietnamese preview content and related records for the development database."""

import hashlib
from datetime import datetime, timedelta
from functools import partial
from io import BytesIO
from typing import Any
from uuid import UUID

from PIL import Image
from seed_sample import ROOT, build_rows, sample_id

PREFIX = "bluesteps:green-neighborhood:v1"
PEOPLE = ("Minh Anh", "Gia Huy", "Thảo Vy")
TOPICS = ("Phân loại rác", "Tái chế", "Sống xanh")
SLUGS = ("chai-hdpe", "bia-song", "lo-thuy-tinh")
ITEMS = ("Chai nước giặt HDPE", "Bìa carton sóng", "Lọ thủy tinh đựng gia vị")
CATEGORIES = ("Bao bì nhựa cứng", "Giấy và bìa đóng gói", "Bao bì thủy tinh")
MATERIALS = ("Nhựa HDPE", "Carton sóng", "Thủy tinh bao bì")
KINDS = ("plastic", "paper", "glass")
CLASSES = ("plastic", "cardboard", "glass")
STEPS = (
    ["Dùng hết sản phẩm trong chai.", "Kiểm tra ký hiệu HDPE số 2 trên thân chai.", "Giữ chai sạch trước khi giao."],
    ["Gỡ lớp nhựa và vật liệu chèn trong hộp.", "Giữ bìa khô.", "Gấp phẳng bìa để tiết kiệm chỗ."],
    ["Đổ hết gia vị còn lại và làm sạch lọ.", "Tách nắp kim loại.", "Để lọ nguyên vẹn vào khay thủy tinh."],
)
POINTS = ("Trạm Vòng Xanh", "Góc Giấy Tuần Hoàn", "Góc Thu Hồi Chai Lọ")
AREAS = ("Hải Châu", "Thanh Khê", "Sơn Trà")
EVENTS = ("Một giờ phân loại bao bì", "Xếp lại những chiếc thùng cũ", "Vòng đời của một chiếc lọ")
ARTICLES = ("Đọc ký hiệu nhựa trên chai", "Chuẩn bị carton trước khi thu gom", "Tách nắp khỏi lọ thủy tinh")
REWARDS = ("Huy hiệu Người phân loại", "Huy hiệu Bạn của giấy", "Huy hiệu Sống tuần hoàn")
POSTS = (
    "Mình gom các chai nhựa cứng riêng với túi mềm để dễ phân loại vào cuối tuần.",
    "Gấp phẳng ba thùng carton xong, góc để vật liệu tái chế gọn hơn hẳn.",
    "Mấy lọ gia vị đã rửa sạch có thể dùng tiếp để đựng hạt và đồ khô.",
)
COMMENTS = (
    "Mình sẽ kiểm tra ký hiệu dưới đáy chai trước khi phân loại.",
    "Để carton ở chỗ khô trước ngày thu gom tiện hơn nhiều.",
    "Tách nắp ngay khi rửa lọ là một cách dễ nhớ.",
)


def build_app_demo_rows(now: datetime) -> dict[str, list[dict[str, Any]]]:
    rows = build_rows(prefix=PREFIX)
    ident = partial(sample_id, prefix=PREFIX)
    source = {"title": "BlueSteps — Sổ tay phân loại"}

    def add(table: str, **values: Any) -> None:
        rows.setdefault(table, []).append(values)

    for index in range(3):
        i = index + 1
        uid = ident("users", i)
        # Two completed uploads cover the attachments. The third upload is still in progress.
        asset_owner = ident("users", 1 if i == 3 else i)
        point = ident("collection_points", i)
        event = ident("events", i)
        item = ident("waste_items", i)
        area = AREAS[index]
        slug = SLUGS[index]
        steps = STEPS[index]
        topic = TOPICS[index]
        address = f"Khu trải nghiệm BlueSteps, {area}, Đà Nẵng"
        day = now - timedelta(days=9 - i)
        end = day + timedelta(hours=2)

        def update(table: str, row_index: int = index, **values: Any) -> None:
            rows[table][row_index].update(values)

        update(
            "users", email_normalized=f"vuon-xanh-{i}@bluesteps.example.invalid", created_at=day - timedelta(days=30)
        )
        update("profiles", display_name=PEOPLE[index], bio="Thích tái sử dụng đồ cũ và học cách phân loại tại nhà.")
        update("sessions", device_label=("Điện thoại Android", "iPhone", "Trình duyệt máy tính")[index])
        update("consent_records", policy_version="2026-11-v1")
        update("rate_limits", scope="identity.preview")
        update("audit_logs", action="catalog.reviewed", reason="Hoàn tất rà soát nội dung.", request_id=f"green-{uid}")
        update("outbox_events", event_type="notification.created", payload={"userId": str(uid), "category": "activity"})
        update("idempotency_records", operation="content.preview", key=f"green-{uid}", response_safe={"status": "ok"})
        update("waste_categories", code=f"bao-bi-{slug}", name=CATEGORIES[index], handbook_key="recycle")
        update("waste_materials", code=f"vat-lieu-{slug}", name=MATERIALS[index])
        update(
            "waste_items",
            code=slug,
            name=ITEMS[index],
            steps=steps,
            sources=[source],
            handbook_kind=KINDS[index],
            synthetic=False,
        )
        update(
            "scans",
            result_mode="model",
            input_kind="library",
            result_item_id=item,
            predicted_class=CLASSES[index],
            confidence=(0.94, 0.91, 0.96)[index],
            model_name="EfficientNetB0-FastKAN",
            created_at=day,
        )
        update("sorting_actions", reported_weight_kg=(0.25, 1.20, 0.65)[index], created_at=day)
        update(
            "rewards",
            code=f"huy-hieu-{slug}",
            name=REWARDS[index],
            category="other",
            synthetic=False,
            description="Huy hiệu số trong BlueSteps dành cho thành viên tích điểm.",
        )
        update("redemptions", status="fulfilled", created_at=end)
        update("reward_inventory", on_hand=24, reserved=0)
        update("point_ledger", created_at=end)
        update(
            "collection_points",
            code=f"diem-{slug}",
            name=POINTS[index],
            address=address,
            area=f"{area}, Đà Nẵng",
            hours="Thứ Bảy, 08:00–11:00",
            synthetic=False,
            staffed=True,
            schedule_known=True,
            entrance_label="Khu trải nghiệm BlueSteps",
            handover_instructions="Để vật liệu đã phân loại vào khay có tên tương ứng.",
        )
        update("point_reviews", body=COMMENTS[index])
        update(
            "point_proposals",
            submitted_by=asset_owner,
            name=f"Khay nhận {MATERIALS[index].lower()}",
            address=address,
            hours="Thứ Bảy, 08:00–11:00",
            submitted_at=day,
        )
        update(
            "point_reports", submitted_by=asset_owner, description="Biển hướng dẫn phân loại bị mờ.", observed_at=day
        )
        update(
            "events",
            code=f"hoat-dong-{slug}",
            title=EVENTS[index],
            location=address,
            topic=topic,
            description=f"Thực hành phân loại {MATERIALS[index].lower()} và trao đổi cách tái sử dụng tại nhà.",
            starts_at=day,
            ends_at=end,
            reserved_count=1,
            synthetic=False,
            details={"volunteerRoles": ["Hỗ trợ phân loại"], "preparation": steps[0]},
        )
        update("event_collections", name=f"Hoạt động xanh của {PEOPLE[index]}")
        update(
            "articles",
            code=f"so-tay-{slug}",
            title=ARTICLES[index],
            summary=steps[0],
            topic=topic,
            blocks=[{"type": "paragraph", "text": step} for step in steps],
            sources=[source],
            synthetic=False,
        )
        update("followed_topics", topic=topic)
        update("posts", user_id=asset_owner, body=POSTS[index], topic=topic)
        update("comments", body=COMMENTS[index])
        update("blocks", blocked_user_id=ident("users", (index + 2) % 3 + 1))
        update("conversations", direct_key=f"green-notes:{uid}")
        update("conversation_members", user_id=asset_owner)
        update("messages", user_id=asset_owner, body=POSTS[index])
        update(
            "notifications",
            title="Đến giờ điểm danh",
            body="Mở BlueSteps để ghi nhận hoạt động xanh hôm nay.",
            target_path="/rewards",
        )

        registration = ident("event_registrations", i)
        organizer = ident("users", i % 3 + 1)
        add(
            "event_registrations",
            id=registration,
            user_id=uid,
            event_id=event,
            full_name=PEOPLE[index],
            attendee_count=1,
            volunteer_role="Hỗ trợ phân loại",
            phone=f"000000000{i}",
            email=rows["users"][index]["email_normalized"],
            safety_consent=True,
            contact_consent=True,
            checked_in_at=day,
            checked_in_by=organizer,
            created_at=day - timedelta(days=2),
            updated_at=day,
        )
        add("event_organizers", event_id=event, user_id=organizer)
        add(
            "event_feedback",
            id=ident("event_feedback", i),
            registration_id=registration,
            user_id=uid,
            event_id=event,
            rating=(5, 4, 5)[index],
            body=COMMENTS[index],
            created_at=end,
            updated_at=end,
        )
        add("event_reminder_preferences", user_id=uid, enabled=True, offsets=[60])
        add("event_reminder_targets", user_id=uid, event_id=event)
        add(
            "event_reminder_jobs",
            id=ident("event_reminder_jobs", i),
            user_id=uid,
            event_id=event,
            offset_minutes=60,
            preferences_version=1,
            scheduled_for=day - timedelta(hours=1),
            status="dispatched",
            dispatched_at=day - timedelta(hours=1),
            created_at=day - timedelta(days=2),
        )
        add(
            "daily_claims",
            id=ident("daily_claims", i),
            user_id=uid,
            claimed_on=day.date(),
            streak=1,
            points=2,
            rule_version="2026-11-v1",
            created_at=day,
        )
        add("notification_preferences", user_id=uid)
        add(
            "daily_reminder_deliveries",
            user_id=uid,
            reminder_date=(day - timedelta(days=1)).date(),
            notification_id=ident("notifications", i),
        )
        add("article_reading", user_id=uid, article_id=ident("articles", i), progress=(35, 70, 100)[index])
        add("article_searches", id=ident("article_searches", i), user_id=uid, term=MATERIALS[index])
        add("comment_reactions", user_id=organizer, comment_id=ident("comments", i))
        add(
            "personal_targets",
            id=ident("personal_targets", i),
            user_id=uid,
            title=f"Tháng {now.month} sống xanh",
            metric=("sorting_actions", "reported_weight_kg", "event_checkins")[index],
            target=(10, 4, 2)[index],
            starts_on=now.date(),
            ends_on=(now + timedelta(days=30)).date(),
            timezone="Asia/Ho_Chi_Minh",
        )
        add("leaderboard_preferences", user_id=uid)
        guide_code = ("ceramic", "paper", "glass")[index]
        guide_steps = steps if i != 1 else ["Giữ mảnh gốm riêng khỏi chai lọ thủy tinh.", "Bọc kín các cạnh sắc."]
        add(
            "handbook_guides",
            section="material",
            code=guide_code,
            published=True,
            content={
                "section": "material",
                "code": guide_code,
                "title": "Đồ gốm đã vỡ" if i == 1 else ARTICLES[index],
                "summary": guide_steps[0],
                "handling": guide_steps,
                "sources": [source],
                "revision": 1,
                "reviewedOn": now.date().isoformat(),
            },
        )
        add("member_follows", user_id=uid, followed_user_id=organizer)
        add("hidden_posts", user_id=uid, post_id=ident("posts", i % 3 + 1))
        add("friendships", requester_id=uid, recipient_id=organizer, accepted_at=day)
        add("post_drafts", user_id=uid, content={"body": POSTS[index], "visibility": "public", "topic": topic})
        add("point_opening_hours", point_id=point, weekday=5, start_min=480, end_min=660)
        add(
            "route_stop_replacements",
            id=ident("route_stop_replacements", i),
            route_id=ident("routes", i),
            actor_id=uid,
            old_stop_id=ident("previous_route_stops", i),
            new_stop_id=ident("route_stops", i),
            old_point_id=ident("collection_points", i % 3 + 1),
            new_point_id=point,
        )
        room = ident("game_rooms", i)
        add("game_rooms", id=room, code=room.hex[:12].upper(), host_id=uid, scheduled_at=day)
        add("game_room_players", room_id=room, user_id=uid, joined_at=day - timedelta(minutes=15))

    add_demo_uploads(rows, [ident("media_assets", i) for i in range(1, 4)], now)
    return rows


def add_demo_uploads(rows: dict[str, list[dict[str, Any]]], assets: list[UUID], now: datetime) -> None:
    directory = ROOT / "apps/mobile/assets/images/catalog"
    for index, filename in enumerate(("sample-article-2.png", "sample-article-3.png")):
        with Image.open(directory / filename) as image, BytesIO() as buffer:
            image.thumbnail((480, 480))
            image.convert("RGB").save(buffer, format="JPEG", quality=82)
            data = buffer.getvalue()
            width, height = image.size
        asset = assets[index]
        rows.setdefault("media_assets", []).append(
            dict(
                id=asset,
                user_id=rows["users"][index]["id"],
                client_upload_id=asset,
                kind="image",
                file_name=f"{SLUGS[index]}.jpg",
                mime_type="image/jpeg",
                expected_size=len(data),
                size=len(data),
                sha256=hashlib.sha256(data).hexdigest(),
                width=width,
                height=height,
                content=data,
                completed_at=now,
            )
        )
    # The binary has been uploaded in three parts and is awaiting finalization.
    data = (directory / "sample-event-1.png").read_bytes()
    rows["media_assets"].append(
        dict(
            id=assets[2],
            user_id=rows["users"][2]["id"],
            client_upload_id=assets[2],
            kind="image",
            file_name="hoat-dong-phan-loai.png",
            mime_type="image/png",
            expected_size=len(data),
            size=None,
            sha256=None,
            width=None,
            height=None,
            content=None,
            completed_at=None,
        )
    )
    chunk = 262144
    rows["media_chunks"] = [
        {"asset_id": assets[2], "part": part, "content": data[start : start + chunk]}
        for part, start in enumerate(range(0, len(data), chunk))
    ]
    for table, parent_key, parent_table in (
        ("post_media", "post_id", "posts"),
        ("message_media", "message_id", "messages"),
        ("point_proposal_media", "proposal_id", "point_proposals"),
        ("point_report_media", "report_id", "point_reports"),
    ):
        rows[table] = [
            {parent_key: row["id"], "asset_id": assets[index % 2], "position": 0}
            for index, row in enumerate(rows[parent_table])
        ]
