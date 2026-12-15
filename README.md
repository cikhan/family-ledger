# 📒 우리집 가계부 (family-ledger)

창일님과 애화님이 **각자 폰에서** 카드·현금 지출을 바로 적고, **창일용돈 / 애화용돈 / 생활비** 구분별 합계와 이번 달 전체 합계를 한눈에 보는 모바일 웹 가계부입니다.

- **라이브**: https://cikhan.github.io/family-ledger/
- 설치 없이 링크만 열면 됩니다. 폰 브라우저에서 **홈 화면에 추가**하면 앱처럼 열려요(PWA).

## 지금 상태 — Supabase 연결됨 (두 분 폰 공유)

Supabase 라이브 프로젝트가 연결되어 있어, 창일님·애화님이 각자 폰에서 적은 지출이 **한 합계로 모입니다.**
(주소·키가 비어 있으면 자동으로 이 기기에만 저장되는 로컬 데모 모드로 돌아갑니다.)

- PIN을 아직 `1234` 그대로 쓰고 있으면 화면 위에 바꾸라는 배너가 뜹니다. 설정(⚙) → 가족 PIN 변경에서 바꿔 주세요.
- 지금 PIN이 기억된 기기는 다시 입력하지 않아도 됩니다.

## 디자인 — 종이 가계부 · 에디토리얼 톤

화면은 인쇄물 느낌의 종이 가계부로 맞췄습니다. 기능·데이터 구조는 그대로입니다.

- 종이 `#F6F2E9` / 크림 `#FDFBF6` / 잉크 `#1C1B18`, 포인트는 딥 포레스트 `#1F4E3D`(여유) · 테라코타 `#B84A39`(지출)
- 제목·총액은 `Noto Serif KR`, 본문은 `Noto Sans KR`, 금액 숫자는 `JetBrains Mono`(고정폭)
- 둥근 모서리 대신 0~2px 각진 모서리, 얇은 실선과 2px 오프셋 그림자만 사용 — 그라데이션·번짐 그림자 없음

## 기능

| 구분 | 내용 |
| --- | --- |
| 합계 | 이번 달 전체 합계, 하루 평균, 구분별 금액·건수·비율 바 |
| 입력 | 금액, 구분 1탭 칩(창일용돈/애화용돈/생활비), 결제수단(카드/현금·이체), 작성자(창일/애화 — 마지막 선택 기억), 내용(빠른 메모 칩), 날짜(기본 오늘) |
| 목록 | 날짜별 묶음, 날짜별 합계, 월 이동(‹ 2026년 12월 ›), 구분·작성자 필터, 내역 눌러 수정/삭제(두 번 눌러 확인) |
| 내보내기 | 지금 보고 있는 목록을 CSV로 저장(엑셀 한글 깨짐 없음, 합계 줄 포함) |
| 카드정산 | 하단 **카드정산** 탭 — 월별(`YYYY-MM`) 부부 카드 청구서를 한 화면에서. 4열 엑셀/CSV 업로드, 소유자(창일/애화) 선택, 부부 총합·창일/애화별 합계·카드사별 합계, 검색·필터·삭제, 통합 엑셀/CSV 내보내기 |
| 보안 | 가족 공용 PIN 4~6자리, 통과하면 브라우저에 기억, 로그아웃 버튼 |

## 카드정산 (월말 부부 통합)

하단 탭에서 **카드정산**으로 바궜니다. 애화님과 각자 받은 카드 명세서를 그대로 올리면,
한 화면에서 부부 합계·카드사별 합계를 보고 그대로 엑셀로 합쳐 받을 수 있습니다.

- **올리는 양식**: `날짜, 금액, 내역, 카드사` 4열이면 그대로 읽습니다. (예: `12/7, 10000, 네이버(1/4), 현대카드`)
  - 헤더가 있으면 헤더를 인식해 열 순서가 달라도 되고, 없으면 4열 순서로 읽습니다.
  - `12/7` 같은 짧은 날짜는 **정산월 기준**으로 해를 정합니다. (12월 청구서의 `11/20` → 2026-11-20, `1/5` → 2026-01-05)
  - `1,000` 처럼 쉰표가 든 금액, `합계` 줄, 빈 줄은 자동으로 걸러냅니다.
  - `.xlsx` / `.xls` / `.csv` 지원. 엑셀은 SheetJS(CDN)를 파일을 올릴 때만 불러오고, CSV는 EUC-KR도 읽습니다.
- 올리기 전 **미리보기**에서 건수·합계를 확인하고 저장합니다. 이미 들어 있던 내역은 중복 저장하지 않고 건너뜀니다.
- 잘못 올렸으면 **방금 올린 N건 되돌리기**로 한 번에 취소됩니다.
- **내보내기**: `날짜,금액,내역,카드사,소유자` 열로 CSV/엑셀(.xlsx, 카드사별 요약 시트 포함) 저장. 지금 화면에 보이는 내역(검색·필터 적용 상태)을 저장함니다.

## Supabase 연결 (1회, 5분)

1. https://supabase.com/dashboard/projects → **New Project** (Region: Northeast Asia (Seoul), 무료 플랜)
2. **SQL Editor** → [`supabase-setup.sql`](supabase-setup.sql) 전체 붙여넣기 → **Run**
   - `ledger_entries`(지출 내역), `card_entries`(카드정산 내역), `ledger_settings`(PIN 해시) 테이블과 RPC 함수가 만들어집니다.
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
- 앱은 `verify_family_pin`, `ledger_list`, `ledger_add`, `ledger_update`, `ledger_delete`, `set_family_pin` 과
  `card_list`, `card_add`, `card_add_many`, `card_update`, `card_delete`, `card_delete_batch` **RPC만** 호출하고,
  모든 함수가 **PIN을 확인한 뒤** 동작합니다 (`SECURITY DEFINER`).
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
| `category` | text | `my`(창일용돈) · `wife`(애화용돈) · `living`(생활비) |
| `payment_method` | text | `card` · `cash` |
| `spender` | text | `changil` · `wife` |
| `amount` | integer | 원 단위 |
| `memo` | text | 내용 |
| `created_at` | timestamptz | 자동 |

`card_entries` (월말 카드정산)

| 컬럼 | 형식 | 값 |
| --- | --- | --- |
| `id` | uuid | 자동 |
| `bill_ym` | text | 정산 기준월 `2026-12` |
| `spent_at` | date | 실제 이용일 (청구월과 다를 수 있음) |
| `amount` | integer | 원 단위 (취소·환불은 음수) |
| `memo` | text | 내역 (예: `네이버(1/4)`) |
| `card` | text | 카드사 (예: `현대카드`) |
| `owner` | text | `husband`(창일) · `wife`(애화) |
| `batch` | uuid | 업로드 묶음(되돌리기용) |
| `created_at` | timestamptz | 자동 |

---

만든 사람: 창일님 · Pickle 🥒
