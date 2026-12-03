create or replace function private.valid_question(content jsonb)
returns boolean language plpgsql immutable strict set search_path = '' as $$
begin
  if jsonb_typeof(content) <> 'object'
    or not (content ?& array['category','recruitment','topic','prompt','answer','company','source','tags','notes'])
    or content - array['category','recruitment','difficulty','question_type','programming_language','choices','correct_answers','topic','prompt','answer','company','source','tags','notes'] <> '{}'::jsonb
    or jsonb_typeof(content->'tags') <> 'array'
    or (content ? 'difficulty' and (jsonb_typeof(content->'difficulty') <> 'string' or content->>'difficulty' not in ('unspecified', 'easy', 'medium', 'hard')))
    or (content ? 'question_type' and (jsonb_typeof(content->'question_type') <> 'string' or content->>'question_type' not in ('unspecified', 'single_choice', 'multiple_choice', 'true_false', 'programming')))
    or (content ? 'programming_language' and (jsonb_typeof(content->'programming_language') <> 'string' or content->>'programming_language' not in ('unspecified', 'c', 'cpp')))
    or (content ? 'choices' and jsonb_typeof(content->'choices') <> 'array')
    or (content ? 'correct_answers' and jsonb_typeof(content->'correct_answers') <> 'array')
  then
    return false;
  end if;

  return jsonb_typeof(content->'category') = 'string'
    and content->>'category' in ('written', 'interview')
    and jsonb_typeof(content->'recruitment') = 'string'
    and content->>'recruitment' in ('campus', 'experienced', 'internship', 'unspecified')
    and jsonb_typeof(content->'topic') = 'string' and char_length(content->>'topic') <= 160
    and jsonb_typeof(content->'prompt') = 'string' and char_length(btrim(content->>'prompt')) between 1 and 12000
    and jsonb_typeof(content->'answer') = 'string' and char_length(content->>'answer') <= 24000
    and jsonb_typeof(content->'company') = 'string' and char_length(content->>'company') <= 120
    and jsonb_typeof(content->'source') = 'string' and char_length(content->>'source') <= 2048
    and jsonb_typeof(content->'notes') = 'string' and char_length(content->>'notes') <= 12000
    and jsonb_array_length(content->'tags') <= 20
    and jsonb_array_length(coalesce(content->'choices', '[]'::jsonb)) <= 12
    and jsonb_array_length(coalesce(content->'correct_answers', '[]'::jsonb)) <= 12
    and not exists (
      select from jsonb_array_elements(coalesce(content->'choices', '[]'::jsonb)) as choice(value)
      where jsonb_typeof(value) <> 'string' or char_length(btrim(value #>> '{}')) not between 1 and 500
    )
    and not exists (
      select from jsonb_array_elements(coalesce(content->'correct_answers', '[]'::jsonb)) as answer(value)
      where jsonb_typeof(value) <> 'number' or (value #>> '{}') !~ '^[0-9]+$'
        or (value #>> '{}')::integer >= jsonb_array_length(coalesce(content->'choices', '[]'::jsonb))
    )
    and (coalesce(content->>'question_type', 'unspecified') <> 'programming' or content->>'programming_language' in ('c', 'cpp'))
    and (coalesce(content->>'question_type', 'unspecified') = 'programming' or coalesce(content->>'programming_language', 'unspecified') = 'unspecified')
    and (coalesce(content->>'question_type', 'unspecified') not in ('single_choice', 'multiple_choice') or jsonb_array_length(coalesce(content->'choices', '[]'::jsonb)) = 0 or jsonb_array_length(coalesce(content->'choices', '[]'::jsonb)) >= 2)
    and (coalesce(content->>'question_type', 'unspecified') <> 'true_false' or not (content ? 'choices') or jsonb_array_length(content->'choices') in (0, 2))
    and (coalesce(content->>'question_type', 'unspecified') <> 'single_choice' or jsonb_array_length(coalesce(content->'choices', '[]'::jsonb)) = 0 or jsonb_array_length(coalesce(content->'correct_answers', '[]'::jsonb)) = 1)
    and (coalesce(content->>'question_type', 'unspecified') <> 'multiple_choice' or jsonb_array_length(coalesce(content->'choices', '[]'::jsonb)) = 0 or jsonb_array_length(coalesce(content->'correct_answers', '[]'::jsonb)) >= 1)
    and (coalesce(content->>'question_type', 'unspecified') <> 'true_false' or not (content ? 'correct_answers') or jsonb_array_length(content->'correct_answers') = 1)
    and not exists (
      select from jsonb_array_elements(content->'tags') as tag(value)
      where jsonb_typeof(value) <> 'string' or char_length(btrim(value #>> '{}')) not between 1 and 40
    );
end;
$$;
