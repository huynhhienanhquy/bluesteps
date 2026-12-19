-- Verified on 2026-12-18. Run through publish-catalog after the schema migrations.
select pg_advisory_xact_lock(72192620261216);

do $catalog$
begin
  if (select count(*) from app_private.waste_items where code in (
    'scan-battery','scan-biological','scan-cardboard','scan-clothes','scan-glass',
    'scan-metal','scan-paper','scan-plastic','scan-shoes','scan-trash'
  )) <> 10 then
    raise exception 'The ten scan classification entries must be installed before publishing the catalog';
  end if;
end
$catalog$;

-- Quarantine only the identifiers used by past catalog fixture scripts.
-- Keep foreign keys and historical records intact.
update app_private.waste_items
set published=false, synthetic=true
where (published or not synthetic)
  and (code ~ '^sample-item-[1-9]$' or code in ('bia-song','chai-hdpe','lo-thuy-tinh'));

update app_private.collection_points
set published=false, synthetic=true, version=version+1
where (published or not synthetic)
  and (code ~ '^sample-point-[1-3]$' or code in ('diem-bia-song','diem-chai-hdpe','diem-lo-thuy-tinh'));

update app_private.events
set published=false, synthetic=true, version=version+1
where (published or not synthetic)
  and (code ~ '^sample-event-[1-3]$' or code in ('hoat-dong-bia-song','hoat-dong-chai-hdpe','hoat-dong-lo-thuy-tinh'));

update app_private.articles
set published=false, synthetic=true
where (published or not synthetic)
  and (code ~ '^sample-article-[1-3]$' or code in ('so-tay-bia-song','so-tay-chai-hdpe','so-tay-lo-thuy-tinh'));

update app_private.rewards
set state='retired', synthetic=true, version=version+1
where (state<>'retired' or not synthetic)
  and (code ~ '^sample-reward-[1-3]$' or code in (
    'huy-hieu-bia-song','huy-hieu-chai-hdpe','huy-hieu-lo-thuy-tinh',
    'display-reward-voucher-supermarket','display-reward-voucher-discount','display-reward-voucher-workshop',
    'display-reward-entertainment-cinema','display-reward-entertainment-recycling-tour',
    'display-reward-entertainment-craft','display-reward-other-glass-bottle',
    'display-reward-other-photo-frame','display-reward-other-document-box'
  ));

-- Remove public visibility from fictional authors' content while retaining its history.
update app_private.posts p
set visibility='private', version=version+1
from app_private.users u
where p.user_id=u.id and p.visibility='public'
  and (u.email_normalized ~ '^vuon-xanh-[1-3]@bluesteps\.example\.invalid$'
    or u.email_normalized ~ '^(mai-anh|minh-khang|linh-chi)@community-demo\.bluesteps\.invalid$'
    or u.email_normalized ~ '^sample\.[1-3]@bluesteps\.example\.invalid$');

create temporary table catalog_sources (key text primary key, source jsonb not null) on commit drop;
insert into catalog_sources (key, source)
select key, jsonb_build_object('title', title, 'url', url)
from (values
  ('vn','Bộ Tài nguyên và Môi trường — Hướng dẫn phân loại chất thải rắn sinh hoạt (9368/BTNMT-KSONMT)',
    'https://cdn.thuvienphapluat.vn/uploads/danluatfile/2023/11/08/cong-van-9368-btnmt-kson-2023-ve-phan-loai-chat-thai-ran-sinh-hoat.pdf'),
  ('epa','US EPA — Hướng dẫn tái chế vật liệu thông dụng',
    'https://www.epa.gov/recycle/how-do-i-recycle-common-recyclables'),
  ('compost','US EPA — Ủ phân hữu cơ tại nhà','https://www.epa.gov/recycle/composting-home'),
  ('battery','US EPA — Quản lý pin gia dụng đã qua sử dụng','https://www.epa.gov/recycle/used-household-batteries'),
  ('electronics','Việt Nam Tái Chế — Danh mục thiết bị thu hồi',
    'https://vietnamrecycles.com/viet-nam-tai-che-se-ap-dung-danh-muc-thu-gom-moi-tu-1-11-2021.html'),
  ('dropoff','Việt Nam Tái Chế — Địa điểm thu hồi','https://vietnamrecycles.com/gioi-thieu/dia-diem-thu-hoi'),
  ('cartons','Tetra Pak Việt Nam — Chương trình Chung tay tái chế vỏ hộp giấy',
    'https://www.tetrapak.com/vi-vn/about-tetra-pak/news-and-events/newsarchive/tetra-pak-cartons-for-communities-recycling-platform-vietnam'),
  ('samsung','Samsung Việt Nam — Thu hồi sản phẩm thải bỏ',
    'https://www.samsung.com/vn/support/supportServiceCenter/')
) v(key,title,url);

-- Keep the stable item IDs used by the real classifier and earlier scans.
with references_by_item as (
  select 'scan-'||v.kind as code,
    case when reference.key='vn' then jsonb_build_array(vn.source)
      else jsonb_build_array(vn.source, reference.source) end as sources
  from (values ('battery','battery'),('biological','compost'),('cardboard','epa'),('clothes','vn'),
    ('glass','epa'),('metal','epa'),('paper','epa'),('plastic','epa'),('shoes','vn'),('trash','epa')) v(kind,reference)
  join catalog_sources vn on vn.key='vn'
  join catalog_sources reference on reference.key=v.reference
)
update app_private.waste_items w
set sources=r.sources, revision=w.revision+1
from references_by_item r
where w.code=r.code and w.sources is distinct from r.sources;

insert into app_private.waste_materials(code,name)
values ('electronics','Thiết bị điện, điện tử'), ('beverage-cartons','Vỏ hộp giấy đựng đồ uống')
on conflict(code) do nothing;

-- Each specific item follows the same taxonomy as its classifier group.
insert into app_private.waste_items(code,name,category_id,material_id,icon,steps,sources,published,handbook_kind)
select v.code,v.name,g.category_id,coalesce(m.id,g.material_id),v.icon,to_jsonb(v.steps),
  jsonb_build_array(s.source),true,v.kind
from (values
  ('chai-nhua-pet','Chai đồ uống PET','plastic',null,'water-outline','plastic','epa',
    array['Kiểm tra ký hiệu PET trên chai.','Đổ hết chất lỏng và tráng sạch nếu còn cặn.',
      'Hỏi điểm thu gom cách xử lý nắp và nhãn chai.']),
  ('chai-nhua-hdpe','Chai nước giặt HDPE','plastic',null,'water-outline','plastic','epa',
    array['Kiểm tra ký hiệu HDPE hoặc số 2 trên bao bì.','Dùng hết nước giặt trước khi giao chai.',
      'Hỏi điểm tiếp nhận có nhận chai HDPE và nắp chai hay không.']),
  ('thung-carton-song','Thùng carton sóng','cardboard',null,'cube-outline','paper','epa',
    array['Lấy xốp chèn, túi nhựa và đồ còn bên trong ra.','Gấp phẳng và giữ bìa sạch, khô.',
      'Tách phần dính nhiều thức ăn hoặc dầu mỡ khỏi giấy sạch.']),
  ('vo-hop-do-uong-nhieu-lop','Vỏ hộp sữa và đồ uống nhiều lớp','cardboard','beverage-cartons',
    'cube-outline','paper','cartons',
    array['Dùng hết đồ uống còn lại.','Làm sạch và ép phẳng theo hướng dẫn của nơi tiếp nhận.',
      'Tìm điểm có nhận vỏ hộp đồ uống nhiều lớp.']),
  ('lo-thuy-tinh-gia-vi','Lọ thủy tinh đựng gia vị','glass',null,'flask-outline','glass','epa',
    array['Lấy hết gia vị và tráng lọ.','Tách nắp kim loại để phân loại riêng.',
      'Gom lọ nguyên vẹn theo yêu cầu của nơi tiếp nhận.']),
  ('lon-nuoc-nhom','Lon đồ uống bằng nhôm','metal',null,'cafe-outline','metal','epa',
    array['Đổ hết đồ uống còn lại.','Tráng khi có cặn và gom lon riêng.',
      'Hỏi nơi tiếp nhận trước khi ép dẹp lon.']),
  ('vo-rau-cu','Vỏ rau củ và trái cây','biological',null,'leaf-outline',null,'compost',
    array['Tách bao bì và nhãn dán khỏi vỏ.','Có thể trộn vỏ với lá khô khi ủ tại nhà.',
      'Nếu chuyển giao, kiểm tra cơ sở có nhận loại phụ phẩm này.']),
  ('ba-ca-phe','Bã cà phê','biological',null,'leaf-outline',null,'compost',
    array['Tách viên nang hoặc bao nhựa.','Trộn bã với vật liệu khô nếu ủ tại nhà.',
      'Gom riêng phần bã nếu cơ sở xử lý hữu cơ tiếp nhận.']),
  ('tui-nhua-mem','Túi và màng nhựa mềm','trash',null,'bag-outline','bag','epa',
    array['Dùng lại túi còn nguyên nếu phù hợp.','Giữ túi và màng sạch, khô.',
      'Kiểm tra điểm thu gom riêng cho túi và màng trước khi mang đi.']),
  ('bat-dia-gom-su','Bát đĩa gốm sứ vỡ','trash',null,'restaurant-outline','ceramic','vn',
    array['Gói mảnh vỡ để tránh làm người thu gom bị thương.',
      'Để riêng với chai, lọ thủy tinh tái chế.','Hỏi đơn vị thu gom địa phương về cách chuyển giao.']),
  ('thiet-bi-dien-tu-cu','Điện thoại, máy tính và thiết bị điện tử cũ','battery','electronics',
    'phone-portrait-outline',null,'electronics',
    array['Sao lưu và xóa dữ liệu cá nhân khỏi thiết bị.','Kiểm tra danh mục sản phẩm mà đơn vị thu hồi tiếp nhận.',
      'Mang nguyên thiết bị tới điểm phù hợp, giữ lại pin tích hợp trong máy.'])
) v(code,name,group_code,material_code,icon,kind,reference,steps)
join app_private.waste_items g on g.code='scan-'||v.group_code
join catalog_sources s on s.key=v.reference
left join app_private.waste_materials m on m.code=v.material_code
on conflict(code) do nothing;

-- Supply the material guides referenced by handbook tiles and item links.
insert into app_private.handbook_guides(section,code,content,published)
select 'material',v.code,jsonb_build_object(
  'section','material','code',v.code,'title',v.title,'summary',v.summary,'handling',v.handling,
  'sources',jsonb_build_array(s.source),'relatedKinds',v.related,
  'revision',2,'reviewedOn','2026-12-16'
),true
from (values
  ('paper','Giấy và bìa carton','Giấy sạch, khô và bìa carton là hai nhóm thường được tiếp nhận.',
    array['Tách túi nhựa, xốp và vật liệu chèn.','Gấp hộp carton và giữ giấy tránh mưa.',
      'Hỏi riêng về giấy dính thức ăn và vỏ hộp đồ uống nhiều lớp.'],array['plastic','metal'],'epa'),
  ('glass','Chai và lọ thủy tinh','Bao bì thủy tinh có thể được thu gom riêng theo quy định tại địa phương.',
    array['Đổ hết chất lỏng và làm sạch bao bì.','Tách nắp kim loại.',
      'Để riêng gốm sứ, gương và các loại kính khác.'],array['ceramic','metal'],'epa'),
  ('ceramic','Gốm, sành và sứ','Bát đĩa, đồ gốm là một nhóm cần phân biệt với bao bì thủy tinh.',
    array['Ưu tiên dùng tiếp hoặc cho tặng đồ còn nguyên.','Bọc kín mảnh vỡ và giữ riêng.',
      'Kiểm tra phương thức bàn giao tại nơi cư trú.'],array['glass'],'vn'),
  ('metal','Bao bì và vật dụng kim loại','Xác định vật phẩm trước khi chuyển giao để tìm đúng luồng thu gom.',
    array['Làm rỗng lon đựng thức ăn hoặc đồ uống.','Tách pin khỏi luồng kim loại gia dụng.',
      'Hỏi điểm nhận về đồ có cạnh sắc hoặc bình chứa có áp suất.'],array['battery','glass'],'epa'),
  ('textile','Quần áo và đồ vải','Tách đồ vải còn dùng được và vải đã hỏng để tìm nơi phù hợp.',
    array['Gom riêng đồ sạch và khô.','Ưu tiên sửa, dùng lại hoặc chuyển cho nơi nhận đồ cũ.',
      'Kiểm tra các loại vải và tình trạng mà điểm thu gom tiếp nhận.'],array['rubber'],'vn'),
  ('rubber','Đồ cao su đã qua sử dụng','Cao su và săm, lốp cần được nhận diện riêng khi phân loại.',
    array['Tách khỏi giấy, thủy tinh và bao bì nhựa.','Hỏi nơi bán hoặc cơ sở thu hồi về săm, lốp cũ.',
      'Xác nhận loại cao su được tiếp nhận trước khi vận chuyển.'],array['textile'],'vn')
) v(code,title,summary,handling,related,reference)
join catalog_sources s on s.key=v.reference
on conflict(section,code) do update set content=excluded.content
where not (app_private.handbook_guides.content->'sources' @? '$[*] ? (exists (@.url))');

-- Retire only the previous catalog entries. Preserve IDs used in routes and history.
update app_private.collection_points set published=false,version=version+1
where published and code in (
  'vntc-mm-thang-long','vntc-mm-an-phu','vntc-mm-binh-phu','vntc-nhieu-loc',
  'aeon-carton-long-bien','aeon-carton-ha-dong'
);

-- For locations inside alleys and malls the pin is a navigation landmark.
insert into app_private.collection_points(
  code,name,address,area,latitude,longitude,entrance_label,hours,contact_phone,
  website_url,handover_instructions,schedule_known,published
)
select v.code,v.name,v.address,'Đà Nẵng',v.latitude,v.longitude,v.entrance,v.hours,v.phone,
  v.website,v.instructions,v.schedule_known,true
from (values
  ('samsung-thanh-khe','Điểm thu hồi Samsung Thanh Khê',
    '114 Hoàng Hoa Thám, phường Thanh Khê, Đà Nẵng',16.067175,108.210032,null,
    'Hằng ngày 08:30–17:30, trừ ngày lễ và Tết','1800588889',
    'https://www.samsung.com/vn/support/supportServiceCenter/',
    'Samsung thu hồi thiết bị Samsung thuộc chương trình của hãng tại Việt Nam. Gọi tổng đài để xác nhận thiết bị hoặc loại pin trước khi mang đến.',true),
  ('dn-tram-xanh-tieu-la','Trạm Xanh – Green Da Nang',
    'K129/80 Tiểu La, phường Hòa Cường, Đà Nẵng',16.0448187,108.216813,
    'Ghim tại đầu kiệt 129 Tiểu La. Đi tiếp đến số 80 trong kiệt.',
    'Kiểm tra lịch thu gom của Trạm Xanh trước khi đi',null,
    'https://baodanang.vn/ben-bi-lan-toa-loi-song-xanh-3324276.html',
    'Rửa sạch và phơi khô vỏ hộp sữa. Tách riêng bìa giấy, nhựa và lon nhôm. Hỏi trạm về loại vật liệu được nhận trong từng đợt.',false),
  ('dn-no-waste-to-go','No Waste To Go – Nhận lọ thủy tinh',
    '02 Mỹ An 19, Ngũ Hành Sơn, Đà Nẵng',16.0383868,108.2379165,
    'Ghim tại đầu đường Mỹ An 19. Tìm cửa hàng số 02.',
    'Hằng ngày 09:00–18:00','0828909186','https://nowastetogo.com/',
    'Mang lọ còn nguyên, đã tráng sạch và để khô. Bóc nhãn nếu có thể. Cửa hàng rửa lại lọ để khách khác dùng khi mua hàng.',true),
  ('dn-hm-vincom','H&M – Vincom Ngô Quyền',
    'Vincom Plaza, 910A Ngô Quyền, Sơn Trà, Đà Nẵng',16.0714,108.2303,
    'Tầng 1, gian hàng L1-08',
    'Thứ Hai–Thứ Sáu 10:00–22:00, cuối tuần 09:30–22:00',null,
    'https://www2.hm.com/vi_vn/sustainability-hm/services/rewards.html',
    'Gom quần áo đã qua sử dụng vào túi sạch, kiểm tra túi áo và túi quần. Hỏi nhân viên H&M vị trí thùng thu gom trong cửa hàng.',true),
  ('dn-re-uniqlo-thanh-khe','RE.UNIQLO – AEON MALL Đà Nẵng Thanh Khê',
    '46 Điện Biên Phủ, Thanh Khê, Đà Nẵng',16.06654,108.20428,
    'Tầng 2, cửa hàng UNIQLO',
    'Trung tâm mở 10:00–22:00 ngày thường, 09:00–22:00 cuối tuần. Hỏi cửa hàng về giờ nhận đồ.',
    '02363639888','https://www.uniqlo.com/vn/vi/special-feature/sustainability/re-uniqlo',
    'Chỉ mang trang phục UNIQLO hoặc GU. Giặt sạch, phơi khô và lấy hết đồ cá nhân trong túi trước khi cho vào thùng RE.UNIQLO.',false)
) v(code,name,address,latitude,longitude,entrance,hours,phone,website,instructions,schedule_known)
on conflict(code) do nothing;

-- A migration can reuse a pre-existing material with a different code.
with materials as (
  select code,material_id from app_private.waste_items where code like 'scan-%'
  union all
  select code,id from app_private.waste_materials where code in ('electronics','beverage-cartons')
)
insert into app_private.point_materials(point_id,material_id)
select p.id,m.material_id from (values
  ('samsung-thanh-khe',array['electronics','scan-battery']),
  ('dn-tram-xanh-tieu-la',array['beverage-cartons','scan-cardboard','scan-plastic','scan-metal']),
  ('dn-no-waste-to-go',array['scan-glass']),
  ('dn-hm-vincom',array['scan-clothes']),
  ('dn-re-uniqlo-thanh-khe',array['scan-clothes'])
) v(code,materials)
join app_private.collection_points p on p.code=v.code
join materials m on m.code=any(v.materials)
on conflict do nothing;

insert into app_private.point_opening_hours(point_id,weekday,start_min,end_min)
select p.id,weekday,v.opens,v.closes
from (values
  ('samsung-thanh-khe',0,6,510,1050),
  ('dn-no-waste-to-go',0,6,540,1080),
  ('dn-hm-vincom',0,4,600,1320),
  ('dn-hm-vincom',5,6,570,1320)
) v(code,first_day,last_day,opens,closes)
join app_private.collection_points p on p.code=v.code
cross join lateral generate_series(v.first_day,v.last_day) as weekday
on conflict do nothing;

-- Editorial summaries written for BlueSteps, with links to the primary guidance.
insert into app_private.articles(code,title,summary,topic,blocks,sources,published)
select v.code,v.title,v.summary,v.topic,
  (select jsonb_agg(jsonb_build_object('type','paragraph','text',body) order by sort)
    from unnest(v.paragraphs) with ordinality as paragraphs(body,sort)),
  (select jsonb_agg(s.source order by list.sort)
    from unnest(v.source_keys) with ordinality as list(key,sort) join catalog_sources s using(key)),
  true
from (values
  ('phan-loai-rac-sinh-hoat-tai-nguon','Bắt đầu phân loại rác sinh hoạt tại nhà',
    'Nhận diện chất thải có thể dùng lại, chất thải thực phẩm và phần chất thải sinh hoạt còn lại.',
    'Phân loại rác',array['vn'],
    array[
      'Bắt đầu ở nơi phát sinh nhiều rác nhất trong nhà. Dành chỗ để riêng chai, lon, giấy sạch và những vật liệu mà nơi thu gom thực tế tiếp nhận.',
      'Giữ chất thải thực phẩm riêng để tránh làm ướt giấy và carton. Tách pin, thiết bị điện tử và vật sắc nhọn theo hướng dẫn chuyển giao tại địa phương.',
      'Trước khi đưa rác ra ngoài, kiểm tra lịch, địa điểm và loại rác mà đơn vị thu gom nhận. Cùng các thành viên trong nhà thống nhất cách ghi nhãn từng ngăn.'
    ]),
  ('vo-rau-ba-ca-phe-u-huu-co','Dùng vỏ rau và bã cà phê để ủ hữu cơ',
    'Trộn phụ phẩm thực vật với lá khô để tạo hỗn hợp ủ tại nhà.',
    'Rác hữu cơ',array['compost'],
    array[
      'Gom vỏ rau củ, trái cây và bã cà phê. Bỏ bao bì, nhãn dán và các phần bằng nhựa trước khi cho nguyên liệu vào thùng ủ.',
      'Trộn nguyên liệu ẩm với lá khô để tạo độ thoáng. Đảo khi cần và điều chỉnh độ ẩm nếu hỗn hợp quá khô hoặc bị sũng nước.',
      'Giữ thịt, sữa và dầu mỡ ngoài thùng ủ gia đình. Nếu giao cho cơ sở xử lý hữu cơ, đọc danh mục họ tiếp nhận trước.'
    ]),
  ('gui-thiet-bi-dien-tu-cu','Chuẩn bị điện thoại và máy tính cũ để chuyển giao',
    'Kiểm tra loại thiết bị được nhận, xử lý dữ liệu cá nhân và tìm điểm thu hồi phù hợp.',
    'Rác điện tử',array['electronics','dropoff','samsung'],
    array[
      'Ghi lại loại thiết bị và hãng sản xuất để đối chiếu với danh mục của đơn vị thu hồi. Một chương trình có thể chỉ nhận một số nhóm thiết bị hoặc sản phẩm của các hãng tham gia.',
      'Sao lưu các tệp cần giữ, gỡ thẻ nhớ hoặc SIM có thể tháo và xóa dữ liệu trên thiết bị theo hướng dẫn của nhà sản xuất trước khi chuyển giao.',
      'Đọc danh sách điểm thu hồi và liên hệ để xác nhận giờ nhận. Hỏi hãng sản xuất về cách chuyển giao nếu thiết bị có pin bị hỏng.'
    ]),
  ('vo-hop-giay-do-uong','Tìm nơi tiếp nhận vỏ hộp giấy đựng đồ uống',
    'Phân loại riêng vỏ hộp sữa và nước trái cây nhiều lớp theo yêu cầu của điểm tiếp nhận.',
    'Tái chế',array['cartons','epa'],
    array[
      'Làm rỗng vỏ hộp đựng sữa hoặc đồ uống. Thực hiện các bước chuẩn bị và xử lý ống hút, nắp theo hướng dẫn của chương trình thu gom.',
      'Dùng bản đồ của chương trình Tetra Pak để tra địa điểm. Kiểm tra giờ tiếp nhận và vật liệu nhận tại điểm trước khi mang vỏ hộp đến.',
      'Giữ vỏ hộp riêng nếu nơi nhận giấy thường yêu cầu tách bao bì nhiều lớp. Đừng để chất lỏng còn trong hộp làm ướt giấy và bìa sạch.'
    ]),
  ('pin-gia-dung-da-su-dung','Phân loại pin gia dụng đã qua sử dụng',
    'Đọc nhãn pin và xác nhận loại pin với đơn vị thu gom chuyên biệt.',
    'Rác điện tử',array['battery','samsung'],
    array[
      'Đọc ký hiệu trên pin hoặc xem hướng dẫn của thiết bị. Pin kiềm, pin cúc áo và pin lithium có thể cần cách xử lý khác nhau.',
      'Giữ pin lithium-ion ngoài thùng rác sinh hoạt và thùng tái chế chung. Hỏi điểm nhận về cách bảo quản và vận chuyển loại pin cụ thể đang có.',
      'Với pin tích hợp, hỏi nhà sản xuất hoặc nơi thu hồi thiết bị. Liên hệ nơi tiếp nhận trước khi mang đến nếu pin có dấu hiệu hỏng.'
    ])
) v(code,title,summary,topic,source_keys,paragraphs)
on conflict(code) do nothing;

-- Do not relocate past events or break the links to existing registrations.
update app_private.events set published=false,version=version+1
where published and code in ('kilala-mottainai-2026-12-19','kilala-mottainai-2026-12-20','tdtu-greenova-launch-2026');

-- Only organizers issue tickets. Date-only archives use the local calendar day.
insert into app_private.events(code,title,description,location,topic,starts_at,ends_at,capacity,details,published)
select code,title,description,location,topic,starts_at::timestamptz,ends_at::timestamptz,0,
  jsonb_strip_nulls(jsonb_build_object(
    'registrationMode','external','registrationUrl',registration_url,'sourceUrl',source_url,
    'organizer',organizer,'schedule',schedule::jsonb
  )),true
from (values
  ('dn-bien-ha-khe-2026','Ngày hội Giữ xanh biển Đà Nẵng',
    'Đoàn viên và sinh viên cùng làm sạch bãi biển Nguyễn Tất Thành. Người tham dự có thể mang vật liệu tái chế đến đổi cây xanh.',
    'Công viên biển Hà Khê, phường Thanh Khê, Đà Nẵng','Bảo vệ biển',
    '2026-04-24 00:00+07','2026-04-24 23:59+07','Đoàn phường Thanh Khê và các đơn vị phối hợp',
    null,'https://thanhdoandanang.org.vn/news/sac-mau-co-so/doan-phuong-thanh-khe-to-chuc-ngay-hoi-moi-truong-giu-xanh-bien-da-nang-502.html',
    '[]'),
  ('dn-hai-van-xanh-2026','Ngày hội Hải Vân xanh',
    'Người dân mang rác tái chế đổi lấy cây xanh, xem sản phẩm tái sử dụng và tham gia các hoạt động về kinh tế tuần hoàn.',
    'Phường Hải Vân, Đà Nẵng','Tái chế',
    '2026-10-10 00:00+07','2026-10-10 23:59+07','Phường Hải Vân, GreenViet và FPT Polytechnic Đà Nẵng',
    null,'https://greenviet.org/tin-tuc/hai-van-lan-toa-loi-song-xanh-thuc-day-kinh-te-tuan-hoan-tu-nhung-hanh-dong-cong-dong/',
    '[]'),
  ('dn-truong-hoc-xanh-2026','Trường học xanh – Tuần hoàn rác thải',
    'Học sinh thực hành phân loại vỏ hộp sữa sau giờ uống sữa và tìm hiểu hành trình của bao bì từ lớp học đến nơi tái chế.',
    'Trường Tiểu học Võ Thị Sáu, phường Hải Châu, Đà Nẵng','Phân loại rác',
    '2026-12-07 00:00+07','2026-12-07 23:59+07','GreenU cùng các đối tác của chương trình',
    null,'https://cadn.com.vn/vinamilk-dong-hanh-cung-ngay-hoi-truong-hoc-xanh-tuan-hoan-rac-thai-tai-da-nang-post362101.html',
    '[]'),
  ('dn-marathon-2027','Marathon Quốc tế Đà Nẵng 2027',
    'Giải chạy ven biển với các cự ly 5 km, 10 km, bán marathon và marathon. Xem lịch nhận bộ vật phẩm và đăng ký với ban tổ chức. Khi tham gia, hãy bỏ ly và bao bì đúng nơi quy định dọc đường chạy.',
    'Công viên Biển Đông, Đà Nẵng','Vận động ngoài trời',
    '2027-03-19 09:00+07','2027-03-21 10:00+07','Pulse Active',
    'https://rundanang.com/en/register/','https://danangfantasticity.com/tin-tuc/danang-international-marathon-2027',
    '[{"time":"19/03 · 09:00","title":"Khai mạc và mở khu Expo"},{"time":"20/03 · 06:00","title":"Xuất phát 5 km"},{"time":"21/03 · 03:00","title":"Xuất phát marathon"},{"time":"21/03 · 04:30","title":"Xuất phát bán marathon"},{"time":"21/03 · 05:30","title":"Xuất phát 10 km"}]')
) v(code,title,description,location,topic,starts_at,ends_at,organizer,registration_url,source_url,schedule)
on conflict(code) do nothing;
