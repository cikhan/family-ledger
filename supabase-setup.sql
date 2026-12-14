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
-- PIN 은 PostgreSQL 내장 sha256() 으로 해시합니다. (pgcrypto 확장 불필요)
create or replace function public._fl_pin_ok(p_pin text)
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_catalog
as $$
begin
  return exists (
    select 1
    from public.ledger_settings s
    where s.id = 1
      and s.pin_hash = encode(sha256(convert_to(coalesce(p_pin, ''), 'UTF8')), 'hex')
  );
end;
$$;

revoke all on function public._fl_pin_ok(text) from public;

-- ---------- 기본 PIN = 1234 (앱 설정에서 변경) ----------
insert into public.ledger_settings (id, pin_hash)
select 1, encode(sha256(convert_to('1234', 'UTF8')), 'hex')
where not exists (select 1 from public.ledger_settings where id = 1);

-- ---------- PIN 검증 ----------
create or replace function public.verify_family_pin(p_pin text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
as $$
  select public._fl_pin_ok(p_pin);
$$;

-- ---------- 목록 조회 (기간: p_from 이상 ~ p_to 미만) ----------
create or replace function public.ledger_list(p_pin text, p_from date, p_to date)
returns setof public.ledger_entries
language plpgsql
stable
security definer
set search_path = public, pg_catalog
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
set search_path = public, pg_catalog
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
set search_path = public, pg_catalog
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
set search_path = public, pg_catalog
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
set search_path = public, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_old) then
    return false;
  end if;

  if p_new !~ '^[0-9]{4,6}$' then
    raise exception 'PIN은 숫자 4~6자리여야 합니다.' using errcode = '22023';
  end if;

  update public.ledger_settings
     set pin_hash = encode(sha256(convert_to(p_new, 'UTF8')), 'hex'),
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

-- ============================================================
--  월말 카드정산 (부부 통합) — 카드사 결제예정내역
--  · bill_ym : 정산 기준월 (예: '2026-12'). 12월 청구서 안에 11월 이용분도 들어갑니다.
--  · spent_at: 실제 이용일.  · owner: husband(남편) / wife(아내)
--  · batch   : 엑셀 업로드 묶음 번호(방금 올린 내역 되돌리기에 쓰입니다)
-- ============================================================
create table if not exists public.card_entries (
  id         uuid        primary key default gen_random_uuid(),
  bill_ym    text        not null check (bill_ym ~ '^[0-9]{4}-[0-9]{2}$'),
  spent_at   date        not null,
  amount     integer     not null check (amount <> 0),
  memo       text        not null default '',
  card       text        not null default '',
  owner      text        not null check (owner in ('husband', 'wife')),
  batch      uuid,
  created_at timestamptz not null default now()
);

create index if not exists card_entries_bill_ym_idx
  on public.card_entries (bill_ym, spent_at desc, created_at desc);

alter table public.card_entries enable row level security;
revoke all on public.card_entries from anon, authenticated;

-- 목록(정산월)
create or replace function public.card_list(p_pin text, p_bill_ym text)
returns setof public.card_entries
language plpgsql
stable
security definer
set search_path = public, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  return query
    select *
    from public.card_entries c
    where c.bill_ym = p_bill_ym
    order by c.spent_at desc, c.created_at desc;
end;
$$;

-- 한 건 추가
create or replace function public.card_add(
  p_pin      text,
  p_bill_ym  text,
  p_spent_at date,
  p_amount   integer,
  p_memo     text default '',
  p_card     text default '',
  p_owner    text default 'husband',
  p_batch    uuid default null
)
returns public.card_entries
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_row public.card_entries;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  insert into public.card_entries (bill_ym, spent_at, amount, memo, card, owner, batch)
  values (p_bill_ym, p_spent_at, p_amount, coalesce(p_memo, ''), coalesce(p_card, ''), p_owner, p_batch)
  returning * into v_row;

  return v_row;
end;
$$;

-- 여러 건 한 번에 (엑셀·CSV 업로드)
create or replace function public.card_add_many(p_pin text, p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_n integer := 0;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  if jsonb_typeof(coalesce(p_items, '[]'::jsonb)) <> 'array' then
    raise exception '내역 목록 형식이 올바르지 않습니다.' using errcode = '22023';
  end if;

  if jsonb_array_length(coalesce(p_items, '[]'::jsonb)) > 3000 then
    raise exception '한 번에 3000건까지만 저장할 수 있습니다.' using errcode = '22023';
  end if;

  with src as (
    select (i->>'bill_ym')                 as bill_ym,
           nullif(i->>'spent_at', '')::date as spent_at,
           nullif(i->>'amount', '')::integer as amount,
           coalesce(i->>'memo', '')         as memo,
           coalesce(i->>'card', '')         as card,
           coalesce(i->>'owner', 'husband') as owner,
           nullif(i->>'batch', '')::uuid     as batch
    from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) as i
  ), ins as (
    insert into public.card_entries (bill_ym, spent_at, amount, memo, card, owner, batch)
    select bill_ym, spent_at, amount, memo, card, owner, batch
    from src
    where spent_at is not null
      and amount is not null
      and bill_ym ~ '^[0-9]{4}-[0-9]{2}$'
      and owner in ('husband', 'wife')
    returning 1
  )
  select count(*) into v_n from ins;

  return v_n;
end;
$$;

-- 수정
create or replace function public.card_update(
  p_pin      text,
  p_id       uuid,
  p_bill_ym  text,
  p_spent_at date,
  p_amount   integer,
  p_memo     text default '',
  p_card     text default '',
  p_owner    text default 'husband'
)
returns public.card_entries
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_row public.card_entries;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  update public.card_entries
     set bill_ym  = p_bill_ym,
         spent_at = p_spent_at,
         amount   = p_amount,
         memo     = coalesce(p_memo, ''),
         card     = coalesce(p_card, ''),
         owner    = p_owner
   where id = p_id
  returning * into v_row;

  if v_row.id is null then
    raise exception '카드 내역을 찾을 수 없습니다.' using errcode = 'P0002';
  end if;

  return v_row;
end;
$$;

-- 한 건 삭제
create or replace function public.card_delete(p_pin text, p_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  delete from public.card_entries where id = p_id;
  return found;
end;
$$;

-- 업로드 묶음 되돌리기
create or replace function public.card_delete_batch(p_pin text, p_batch uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_n integer := 0;
begin
  if not public._fl_pin_ok(p_pin) then
    raise exception 'PIN이 맞지 않습니다.' using errcode = '28000';
  end if;

  delete from public.card_entries where batch = p_batch;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

grant execute on function public.card_list(text, text)                                          to anon;
grant execute on function public.card_add(text, text, date, integer, text, text, text, uuid)     to anon;
grant execute on function public.card_add_many(text, jsonb)                                     to anon;
grant execute on function public.card_update(text, uuid, text, date, integer, text, text, text) to anon;
grant execute on function public.card_delete(text, uuid)                                        to anon;
grant execute on function public.card_delete_batch(text, uuid)                                  to anon;

-- 확인용 (선택):
-- select public.verify_family_pin('1234');  -- true 가 나오면 정상
-- select count(*) from public.ledger_entries;
-- select count(*), sum(amount) from public.card_entries where bill_ym = '2026-12';
