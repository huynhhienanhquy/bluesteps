-- Editorial JPEGs are separate from members' private media and evidence.
alter table app_private.articles add column cover_jpeg bytea;
alter table app_private.events add column cover_jpeg bytea;
alter table app_private.collection_points add column cover_jpeg bytea;
