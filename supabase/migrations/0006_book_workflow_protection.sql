-- Correctly permit only the status transitions performed by trusted workflow RPCs.
-- Also allow the rating/read-count trigger functions to update their own metrics.
create or replace function protect_book_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  internal_metrics boolean := coalesce(current_setting('app.allow_book_metrics', true), 'false') = 'true';
  committee_transition boolean := false;
  author_publish boolean := false;
begin
  new.updated_at := now();

  if auth.uid() is null or is_admin() then
    return new;
  end if;

  committee_transition := is_committee() and (
    (old.status = 'submitted' and new.status = 'under_review') or
    (old.status = 'under_review' and new.status in ('approved', 'rejected', 'revision_required'))
  );
  author_publish := old.author_id = auth.uid()
    and old.status = 'approved'
    and new.status = 'published';

  -- These fields are reserved for administration and trusted metric triggers.
  new.is_featured := old.is_featured;
  new.is_editors_pick := old.is_editors_pick;
  new.is_book_of_week := old.is_book_of_week;
  if not internal_metrics then
    new.read_count := old.read_count;
    new.rating_avg := old.rating_avg;
    new.rating_count := old.rating_count;
  end if;

  if new.published_at is distinct from old.published_at and not author_publish then
    new.published_at := old.published_at;
  end if;
  if author_publish then
    new.published_at := now();
  end if;

  if new.status is distinct from old.status then
    if committee_transition or author_publish then
      return new;
    end if;
    -- A writer may only submit a draft or a work returned for revision.
    if not (old.author_id = auth.uid()
      and old.status in ('draft', 'revision_required')
      and new.status in ('draft', 'submitted')) then
      raise exception 'غير مسموح بتغيير حالة العمل بهذه الطريقة';
    end if;
  end if;

  return new;
end;
$$;

-- Keep rating aggregates accurate despite the book-protection trigger.
create or replace function refresh_rating()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  bid uuid := coalesce(new.book_id, old.book_id);
  previous_flag text := coalesce(current_setting('app.allow_book_metrics', true), 'false');
begin
  perform set_config('app.allow_book_metrics', 'true', true);
  update books set
    rating_avg = coalesce((select round(avg(rating)::numeric, 2) from reviews where book_id = bid), 0),
    rating_count = (select count(*) from reviews where book_id = bid)
  where id = bid;
  perform set_config('app.allow_book_metrics', previous_flag, true);
  return null;
end;
$$;

create or replace function increment_read_count(p_book_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  previous_flag text := coalesce(current_setting('app.allow_book_metrics', true), 'false');
begin
  perform set_config('app.allow_book_metrics', 'true', true);
  update books set read_count = read_count + 1
  where id = p_book_id and status = 'published';
  perform set_config('app.allow_book_metrics', previous_flag, true);
end;
$$;

grant execute on function increment_read_count(uuid) to authenticated;
