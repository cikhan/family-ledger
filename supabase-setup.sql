-- ============================================================
--  우리집 가계부 (family-ledger) — Supabase 설정 SQL
--  Supabase 대시보드 → SQL Editor 에 이 파일 전체를 붙여넣고 Run 하세요.
--  여러 번 실행해도 안전합니다.
--
--  만든 뒤 할 일:
--   1) 아래 기본 PIN 은 1234 입니다. 앱 → 설정 → "가족 PIN 변경"에서 꼭 바꿔 주세요.
--   2) Project URL 과 Publishable(anon) key 를 index.html 의 CONFIG 에 넣습니다.
--
--  보안 메모:
--   · 두 테이블은 RLS 를 켜고 정책을 두지 않았습니다. anon 키로는 직접 읽기/쓰기가 불가능합니다.
--   · 오직 아래 SECURITY DEFINER 함수(RPC)만 PIN 을 확인한 뒤 동작합니다.
--   · 공개 저장소에 들어가는 anon(publishable) 키는 원래 공개용 키입니다.
--     service_role(secret) 키는 절대 넣지 마세요.
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- 테이블 ----------
create table if not exists public.ledger_entries (
  id             uuid primary key default gen_random_uuid(),
  spent_at       date        not null default current_date,
  category       text        not null check (category in ('my', 'wife', 'living')),
  payment_method text        not null default 'card' check (payment_method in ('card', 'cash')),
  spender        text        not null check (spender in ('changil', 'wife')),
  amount         integer     not null check (amount > 0),
  memo           text        not null default '',
  created_at     timestamptz not null default now()
);

create index if not exists ledger_entries_spent_at_idx
  on public.ledger_entries (spent_at desc, created_at desc);

create table if not exists public.ledger_settings (
  id         integer     primary key default 1 check (id = 1),
  pin_hash   text        not null,
  updated_at timestamptz not null default now()
);

-- ---------- 접근 차단 (RPC 전용) ----------
alter table public.ledger_entries  enable row level security;
alter table public.ledger_settings enable row level security;

revoke all on public.ledger_entries  from anon, authenticated;
revoke all on public.ledger_settings from anon, authenticated;

-- ---------- PIN 확인 도우미 ----------
create or replace function public._fl_pin_ok(p_pin text)
returns boolean
language sql
stable
security definer
set search_path = public, extensions, pg_catalog
as $$
  select exists (
    select 1
    from public.ledger_settings s
    where s.id = 1
      and s.pin_hash = encode(digest(coalesce(p_pin, ''), 'sha256'), 'hex')
  );
$$;

revoke all on function public._fl_pin_ok(text) from public;

-- ---------- 기본 PIN = 1234 (앱 설정에서 변경) ----------
insert into public.ledger_settings (id, pin_hash)
select 1, encode(digest('1234', 'sha256'), 'hex')
where not exists (select 1 from public.ledger_settings where id = 1);

-- ---------- PIN 검증 ----------
create or replace function public.verify_family_pin(p_pin text)
returns boolean
language sql
stable
security definer
set search_path = public, extensions, pg_catalog
as $$
  select public._fl_pin_ok(p_pin);
$$;

-- ---------- 목록 조회 (기간: p_from 이상 ~ p_to 미만) ----------
create or replace function public.ledger_list(p_pin text, p_from date, p_to date)
returns setof public.ledger_entries
language plpgsql
stable
security definer
set search_path = public, extensions, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  return query
    select *
    from public.ledger_entries e
    where e.spent_at >= p_from
      and e.spent_at <  p_to
    order by e.spent_at desc, e.created_at desc;
end;
$$;

-- ---------- 추가 ----------
create or replace function public.ledger_add(
  p_pin            text,
  p_spent_at       date,
  p_category       text,
  p_payment_method text,
  p_spender        text,
  p_amount         integer,
  p_memo           text default ''
)
returns public.ledger_entries
language plpgsql
security definer
set search_path = public, extensions, pg_catalog
as $$
declare
  v_row public.ledger_entries;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  insert into public.ledger_entries (spent_at, category, payment_method, spender, amount, memo)
  values (coalesce(p_spent_at, current_date), p_category, p_payment_method, p_spender, p_amount, coalesce(p_memo, ''))
  returning * into v_row;

  return v_row;
end;
$$;

-- ---------- 수정 ----------
create or replace function public.ledger_update(
  p_pin            text,
  p_id             uuid,
  p_spent_at       date,
  p_category       text,
  p_payment_method text,
  p_spender        text,
  p_amount         integer,
  p_memo           text default ''
)
returns public.ledger_entries
language plpgsql
security definer
set search_path = public, extensions, pg_catalog
as $$
declare
  v_row public.ledger_entries;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  update public.ledger_entries
     set spent_at       = coalesce(p_spent_at, spent_at),
         category       = p_category,
         payment_method = p_payment_method,
         spender        = p_spender,
         amount         = p_amount,
         memo           = coalesce(p_memo, '')
   where id = p_id
  returning * into v_row;

  if v_row.id is null then
    raise exception '내역을 찾을 수 없습니다.' using errcode = 'P0002';
  end if;

  return v_row;
end;
$$;

-- ---------- 삭제 ----------
create or replace function public.ledger_delete(p_pin text, p_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, extensions, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  delete from public.ledger_entries where id = p_id;
  return found;
end;
$$;

-- ---------- PIN 변경 ----------
create or replace function public.set_family_pin(p_old text, p_new text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_old) then
    return false;
  end if;

  if p_new !~ '^[0-9]{4,6}$' then
    raise exception 'PIN은 숫자 4~6자리여야 합니다.' using errcode = '22023';
  end if;

  update public.ledger_settings
     set pin_hash = encode(digest(p_new, 'sha256'), 'hex'),
         updated_at = now()
   where id = 1;

  return true;
end;
$$;

-- ---------- 앱(anon)이 RPC를 부를 수 있게 허용 ----------
grant execute on function public.verify_family_pin(text)                             to anon;
grant execute on function public.ledger_list(text, date, date)                       to anon;
grant execute on function public.ledger_add(text, date, text, text, text, integer, text) to anon;
grant execute on function public.ledger_update(text, uuid, date, text, text, text, integer, text) to anon;
grant execute on function public.ledger_delete(text, uuid)                           to anon;
grant execute on function public.set_family_pin(text, text)                          to anon;

-- 확인용 (선택):
-- select public.verify_family_pin('1234');  -- true 가 나오면 정상
-- select count(*) from public.ledger_entries;
