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
    and content->>'recruitment' in ('campus', 'experienced', 'internship', 'unspecified')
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
