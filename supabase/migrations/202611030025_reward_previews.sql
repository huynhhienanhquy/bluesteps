alter table app_private.rewards
  add column preview_user_id uuid references app_private.users on delete set null,
  add constraint reward_preview_is_private
    check (preview_user_id is null or (synthetic and state = 'retired'));
