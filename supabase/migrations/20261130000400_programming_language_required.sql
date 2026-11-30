alter table public.questions add constraint questions_programming_language_required
  check (
    coalesce(content->>'question_type', 'unspecified') <> 'programming'
    or coalesce(content->>'programming_language', 'unspecified') in ('c', 'cpp')
  );

alter table public.question_drafts add constraint drafts_programming_language_required
  check (
    coalesce(content->>'question_type', 'unspecified') <> 'programming'
    or coalesce(content->>'programming_language', 'unspecified') in ('c', 'cpp')
  );

alter table public.question_drafts add constraint draft_base_programming_language_required
  check (
    base_content is null
    or coalesce(base_content->>'question_type', 'unspecified') <> 'programming'
    or coalesce(base_content->>'programming_language', 'unspecified') in ('c', 'cpp')
  );
