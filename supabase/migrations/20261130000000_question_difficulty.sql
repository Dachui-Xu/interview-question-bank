create or replace function private.valid_question(content jsonb)
returns boolean language plpgsql immutable strict set search_path = '' as $$
begin
  if jsonb_typeof(content) <> 'object'
    or not (content ?& array['category','recruitment','topic','prompt','answer','company','source','tags','notes'])
    or content - array['category','recruitment','difficulty','topic','prompt','answer','company','source','tags','notes'] <> '{}'::jsonb
    or jsonb_typeof(content->'tags') <> 'array'
    or (content ? 'difficulty' and (
      jsonb_typeof(content->'difficulty') <> 'string'
      or content->>'difficulty' not in ('unspecified', 'easy', 'medium', 'hard')
    ))
  then
    return false;
  end if;

  return jsonb_typeof(content->'category') = 'string'
    and content->>'category' in ('written', 'interview')
    and jsonb_typeof(content->'recruitment') = 'string'
    and content->>'recruitment' in ('campus', 'experienced', 'unspecified')
    and jsonb_typeof(content->'topic') = 'string'
    and char_length(content->>'topic') <= 160
    and jsonb_typeof(content->'prompt') = 'string'
    and char_length(btrim(content->>'prompt')) between 1 and 12000
    and jsonb_typeof(content->'answer') = 'string'
    and char_length(content->>'answer') <= 24000
    and jsonb_typeof(content->'company') = 'string'
    and char_length(content->>'company') <= 120
    and jsonb_typeof(content->'source') = 'string'
    and char_length(content->>'source') <= 2048
    and jsonb_typeof(content->'notes') = 'string'
    and char_length(content->>'notes') <= 12000
    and jsonb_array_length(content->'tags') <= 20
    and not exists (
      select from jsonb_array_elements(content->'tags') as tag(value)
      where jsonb_typeof(value) <> 'string'
        or char_length(btrim(value #>> '{}')) not between 1 and 40
    );
end;
$$;

alter table public.questions add column display_order integer;
grant update (display_order) on public.questions to authenticated;

with ranked as (
  select id, row_number() over (
    partition by owner_id, content->>'topic', content->>'company', content->>'category', content->>'recruitment'
    order by created_at asc, id asc
  ) - 1 as display_order
  from public.questions
  where nullif(content->>'topic', '') is not null
)
update public.questions q set display_order = ranked.display_order
from ranked where q.id = ranked.id;

create or replace function public.approve_question_draft(
  draft_id uuid,
  expected_version integer,
  approved_content jsonb
)
returns uuid language plpgsql security invoker set search_path = '' as $$
declare
  draft public.question_drafts;
  saved_id uuid;
  next_order integer;
begin
  select * into draft from public.question_drafts
    where id = draft_id and owner_id = (select auth.uid()) for update;
  if not found or draft.version <> expected_version then
    raise exception 'draft_changed';
  end if;

  if draft.question_id is null then
    if nullif(approved_content->>'topic', '') is not null then
      select coalesce(max(q.display_order) + 1, 0) into next_order from public.questions q
        where q.owner_id = (select auth.uid())
          and jsonb_build_array(q.content->>'topic', q.content->>'company', q.content->>'category', q.content->>'recruitment')
            = jsonb_build_array(approved_content->>'topic', approved_content->>'company', approved_content->>'category', approved_content->>'recruitment');
    end if;
    insert into public.questions (content, display_order) values (approved_content, next_order) returning id into saved_id;
  else
    if jsonb_build_array(draft.base_content->>'topic', draft.base_content->>'company', draft.base_content->>'category', draft.base_content->>'recruitment')
      <> jsonb_build_array(approved_content->>'topic', approved_content->>'company', approved_content->>'category', approved_content->>'recruitment')
      and nullif(approved_content->>'topic', '') is not null then
      select coalesce(max(q.display_order) + 1, 0) into next_order from public.questions q
        where q.owner_id = (select auth.uid()) and q.id <> draft.question_id
          and jsonb_build_array(q.content->>'topic', q.content->>'company', q.content->>'category', q.content->>'recruitment')
            = jsonb_build_array(approved_content->>'topic', approved_content->>'company', approved_content->>'category', approved_content->>'recruitment');
      update public.questions set content = approved_content, display_order = next_order
        where id = draft.question_id and owner_id = (select auth.uid()) and version = draft.base_version returning id into saved_id;
    else
      update public.questions set content = approved_content
        where id = draft.question_id and owner_id = (select auth.uid()) and version = draft.base_version returning id into saved_id;
    end if;
    if not found then
      raise exception 'question_changed';
    end if;
  end if;

  delete from public.question_drafts where id = draft.id;
  return saved_id;
end;
$$;

create function public.reorder_topic_questions(question_ids uuid[])
returns void language plpgsql security invoker set search_path = '' as $$
declare
  reference_content jsonb;
  expected_count integer;
begin
  if coalesce(cardinality(question_ids), 0) < 1 or cardinality(question_ids) > 500
    or (select count(distinct item) from unnest(question_ids) as items(item)) <> cardinality(question_ids)
  then
    raise exception 'invalid_topic_order';
  end if;

  select content into reference_content from public.questions
    where id = question_ids[1] and owner_id = (select auth.uid());
  if not found or nullif(reference_content->>'topic', '') is null then
    raise exception 'invalid_topic_order';
  end if;

  select count(*) into expected_count from public.questions q
    where q.owner_id = (select auth.uid())
      and jsonb_build_array(q.content->>'topic', q.content->>'company', q.content->>'category', q.content->>'recruitment')
        = jsonb_build_array(reference_content->>'topic', reference_content->>'company', reference_content->>'category', reference_content->>'recruitment');
  if expected_count <> cardinality(question_ids) or exists (
    select from unnest(question_ids) as ids(id)
      left join public.questions q on q.id = ids.id and q.owner_id = (select auth.uid())
    where q.id is null
      or jsonb_build_array(q.content->>'topic', q.content->>'company', q.content->>'category', q.content->>'recruitment')
        <> jsonb_build_array(reference_content->>'topic', reference_content->>'company', reference_content->>'category', reference_content->>'recruitment')
  ) then
    raise exception 'invalid_topic_order';
  end if;

  update public.questions q set display_order = ids.ordinality - 1
    from unnest(question_ids) with ordinality as ids(id, ordinality)
    where q.id = ids.id and q.owner_id = (select auth.uid());
end;
$$;

revoke all on function public.reorder_topic_questions(uuid[]) from public, anon, service_role;
grant execute on function public.reorder_topic_questions(uuid[]) to authenticated;
