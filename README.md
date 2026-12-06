# 📒 우리집 가계부 (family-ledger)

창일님과 아내분이 **각자 폰에서** 카드·현금 지출을 바로 적고, **내 용돈 / 와이프 용돈 / 생활비** 구분별 합계와 이번 달 전체 합계를 한눈에 보는 모바일 웹 가계부입니다.

- **라이브**: https://cikhan.github.io/family-ledger/
- 설치 없이 링크만 열면 됩니다. 폰 브라우저에서 **홈 화면에 추가**하면 앱처럼 열려요(PWA).

## 지금 상태 — 로컬 데모 모드

아직 Supabase 프로젝트가 연결되지 않아, 지금은 **이 브라우저(localStorage)에만 저장되는 데모 모드**로 동작합니다. 화면 위에 데모 안내 배너가 뜹니다.
Supabase를 연결하면 두 분 폰이 같은 데이터를 보고, 각자 적은 지출이 **한 합계로 모입니다.**

- 처음 들어오는 **기본 PIN은 `1234`** 입니다. 설정(⚙) → 가족 PIN 변경에서 꼭 바꿔 주세요.
- 데모 모드의 PIN·내역은 그 기기에만 저장됩니다. (다른 폰과 공유되지 않음)

## 기능

| 구분 | 내용 |
| --- | --- |
| 합계 | 이번 달 전체 합계, 하루 평균, 구분별 금액·건수·비율 바 |
| 입력 | 금액, 구분 1탭 칩(내 용돈/와이프 용돈/생활비), 결제수단(카드/현금·이체), 작성자(창일/와이프 — 마지막 선택 기억), 내용(빠른 메모 칩), 날짜(기본 오늘) |
| 목록 | 날짜별 묶음, 날짜별 합계, 월 이동(‹ 2026년 12월 ›), 구분·작성자 필터, 내역 눌러 수정/삭제(두 번 눌러 확인) |
| 내보내기 | 지금 보고 있는 목록을 CSV로 저장(엑셀 한글 깨짐 없음, 합계 줄 포함) |
| 보안 | 가족 공용 PIN 4~6자리, 통과하면 브라우저에 기억, 로그아웃 버튼 |

## Supabase 연결 (1회, 5분)

1. https://supabase.com/dashboard/projects → **New Project** (Region: Northeast Asia (Seoul), 무료 플랜)
2. **SQL Editor** → [`supabase-setup.sql`](supabase-setup.sql) 전체 붙여넣기 → **Run**
   - `ledger_entries`(지출 내역), `ledger_settings`(PIN 해시) 테이블과 RPC 함수가 만들어집니다.
   - 여러 번 실행해도 안전합니다.
3. **Project Settings → API** 에서 **Project URL** 과 **Publishable key**(또는 anon key) 복사
4. `index.html` 의 아래 두 줄을 채우고 커밋·푸시하면 끝:

```js
const CONFIG = {
  SUPABASE_URL: "https://xxxxxxxx.supabase.co",
  SUPABASE_PUBLISHABLE_KEY: "sb_publishable_...",
};
```

5. 앱 → ⚙ 설정 → **가족 PIN 변경**으로 기본 `1234`를 새 PIN으로 바꿔 주세요.

> ⚠️ `service_role`(secret) 키는 절대 넣지 마세요. 공개 저장소에 들어가야 하는 건 **publishable(anon) 키**뿐입니다.

### 보안 구조

- 두 테이블 모두 **RLS 켜짐 + 정책 없음** → anon 키로 테이블을 직접 읽거나 쓸 수 없습니다.
- 앱은 `verify_family_pin`, `ledger_list`, `ledger_add`, `ledger_update`, `ledger_delete`, `set_family_pin` **RPC만** 호출하고, 모든 함수가 **PIN을 확인한 뒤** 동작합니다 (`SECURITY DEFINER`).
- PIN은 DB에 **SHA-256 해시**로만 저장됩니다.
- PIN은 가족끼리만 공유하세요. PIN을 아는 사람은 내역을 볼 수 있습니다.

## 구성 파일

```
index.html             앱 전체 (HTML/CSS/JS 한 파일, 빌드 없음)
manifest.webmanifest   PWA 매니페스트 (홈 화면 추가)
sw.js                  서비스 워커 (오프라인 시 마지막 화면)
icons/                 앱 아이콘 (192·512·apple-touch)
supabase-setup.sql     Supabase 테이블 + RPC + RLS 설정
```

## 로컬에서 실행

`index.html` 을 그냥 열어도 되지만, PWA·서비스워커까지 확인하려면:

```bash
python3 -m http.server 8123
# http://localhost:8123
```

## 데이터 모델

`ledger_entries`

| 컬럼 | 형식 | 값 |
| --- | --- | --- |
| `id` | uuid | 자동 |
| `spent_at` | date | 지출 날짜 |
| `category` | text | `my`(내 용돈) · `wife`(와이프 용돈) · `living`(생활비) |
| `payment_method` | text | `card` · `cash` |
| `spender` | text | `changil` · `wife` |
| `amount` | integer | 원 단위 |
| `memo` | text | 내용 |
| `created_at` | timestamptz | 자동 |

---

만든 사람: 창일님 · Pickle 🥒
