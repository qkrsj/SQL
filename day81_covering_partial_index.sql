-- Day 81: 커버링 인덱스·부분 인덱스·표현식 인덱스와 sargable 조건 (EXPLAIN QUERY PLAN으로 확인)
-- 목표: "인덱스를 만들었는데 왜 안 타지?"를 스스로 진단한다. 테이블을 다시 읽지 않는 커버링 인덱스,
--       일부 행만 담는 부분 인덱스, 함수 결과를 담는 표현식 인덱스를 만들고,
--       인덱스를 무력화하는 WHERE 작성 습관(컬럼에 함수 씌우기)을 고친다.

-- 개념 설명
--   sargable(Search ARGument ABLE) 조건: 인덱스 탐색(SEARCH)에 쓸 수 있는 형태의 조건.
--     컬럼을 가공하지 않고 "컬럼 <비교연산자> 상수" 로 쓰면 sargable.
--     WHERE strftime('%Y-%m', d) = '2026-03'  처럼 컬럼에 함수를 씌우면 non-sargable → 인덱스 범위 탐색 불가.
--     → WHERE d >= '2026-03-01' AND d < '2026-04-01' 처럼 반열린 구간으로 바꿔 쓴다.
--   커버링 인덱스(covering index): 쿼리에 필요한 모든 컬럼이 인덱스 안에 있어 테이블 본체를 읽지 않아도 되는 인덱스.
--     EXPLAIN 에 "USING COVERING INDEX" 로 표시된다. 필요한 컬럼이 하나라도 인덱스에 없으면 일반 INDEX 로 바뀐다.
--     복합 인덱스 컬럼 순서: 같다(=) 조건 컬럼 먼저, 범위·정렬 컬럼 뒤, 단순히 값만 읽는 컬럼(SELECT 전용)은 맨 끝.
--   표현식 인덱스: 컬럼이 아니라 식(LOWER(email) 등)의 결과를 인덱싱. 쿼리의 식이 인덱스의 식과 똑같이 써야 사용된다.
--   부분 인덱스(partial index): CREATE INDEX ... WHERE 조건 → 조건을 만족하는 행만 인덱스에 담는다.
--     장점: 인덱스가 작고 쓰기 비용이 적다. 주의: 쿼리 WHERE 가 인덱스 조건을 "포함(implies)"해야 사용된다.
--   [방언 차이]
--     EXPLAIN QUERY PLAN 은 SQLite 문법이다. MySQL 은 EXPLAIN (Extra 열의 "Using index" = 커버링), PostgreSQL 은
--       EXPLAIN (Index Only Scan = 커버링). 계획 문구는 DB·버전마다 다르니 "SCAN(전체) vs SEARCH(탐색)" 의미로 읽을 것.
--     부분 인덱스: SQLite·PostgreSQL 지원, MySQL 은 미지원(대신 생성 열 + 인덱스 등으로 우회).
--     표현식 인덱스: SQLite·PostgreSQL 지원, MySQL 8.0.13 부터 함수 인덱스 CREATE INDEX i ON t ((LOWER(email))) (괄호 두 겹).
--     PostgreSQL 커버링: CREATE INDEX ... INCLUDE (amount) 로 "탐색 키가 아닌 포함 컬럼"을 지정할 수 있다.
--     SQLite 의 계획 문구는 버전에 따라 조금 다를 수 있다(아래 결과는 SQLite 3.55 기준).
--     EXPLAIN 결과의 다른 열(id, parent, notused)은 생략하고 마지막 detail 문구만 적는다.

DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    id          INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    status      TEXT NOT NULL,          -- 'paid' / 'pending' / 'cancelled'
    amount      INTEGER NOT NULL,
    ordered_at  TEXT NOT NULL,          -- 'YYYY-MM-DD'
    email       TEXT NOT NULL
);

-- 1000행 생성: 고객 50명, 상태는 id % 10 으로 결정(대부분 paid, 일부 pending, 소수 cancelled)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 1000)
INSERT INTO orders (id, customer_id, status, amount, ordered_at, email)
SELECT n,
       n % 50 + 1,
       CASE WHEN n % 10 = 0 THEN 'cancelled' WHEN n % 10 IN (1, 2) THEN 'pending' ELSE 'paid' END,
       (n % 7 + 1) * 1000,
       date('2026-01-01', '+' || (n % 365) || ' day'),
       'User' || (n % 50 + 1) || '@Example.com'
FROM seq;

SELECT COUNT(*) AS total,
       SUM(status = 'pending')   AS pending_cnt,
       SUM(status = 'cancelled') AS cancelled_cnt
FROM orders;
-- 결과: (1000, 200, 100)

-- 1) 인덱스가 없을 때 → 단일 인덱스 → 커버링 인덱스 순서로 계획이 어떻게 바뀌는지 본다.
EXPLAIN QUERY PLAN
SELECT SUM(amount) FROM orders WHERE customer_id = 7 AND status = 'paid';
-- 결과: SCAN orders                                        ← 1000행을 전부 읽는다

CREATE INDEX idx_cust ON orders (customer_id);
EXPLAIN QUERY PLAN
SELECT SUM(amount) FROM orders WHERE customer_id = 7 AND status = 'paid';
-- 결과: SEARCH orders USING INDEX idx_cust (customer_id=?)
--       ← 고객 7 의 행만 찾지만, status·amount 를 확인하려고 각 행마다 테이블 본체를 다시 읽는다

CREATE INDEX idx_cover ON orders (customer_id, status, amount);   -- = 조건 2개 + SELECT 에 쓰는 amount
EXPLAIN QUERY PLAN
SELECT SUM(amount) FROM orders WHERE customer_id = 7 AND status = 'paid';
-- 결과: SEARCH orders USING COVERING INDEX idx_cover (customer_id=? AND status=?)
--       ← 테이블을 읽지 않고 인덱스만으로 끝난다
SELECT SUM(amount) FROM orders WHERE customer_id = 7 AND status = 'paid';
-- 결과: 78000

-- SELECT 에 인덱스에 없는 컬럼(email)이 하나만 끼어도 커버링이 풀린다.
EXPLAIN QUERY PLAN
SELECT SUM(amount), MAX(email) FROM orders WHERE customer_id = 7 AND status = 'paid';
-- 결과: SEARCH orders USING INDEX idx_cover (customer_id=? AND status=?)   ← "COVERING" 이 사라짐

-- 커버링 인덱스는 정렬도 공짜로 해 준다: (customer_id, status) 가 고정되면 amount 는 인덱스 안에서 이미 정렬돼 있다.
EXPLAIN QUERY PLAN
SELECT id, amount FROM orders WHERE customer_id = 7 AND status = 'paid' ORDER BY amount DESC LIMIT 3;
-- 결과: SEARCH orders USING COVERING INDEX idx_cover (customer_id=? AND status=?)
--       ← "USE TEMP B-TREE FOR ORDER BY" 가 없다 = 별도 정렬 작업이 없다 (id 는 rowid 라 인덱스에 자동 포함)
SELECT amount FROM orders WHERE customer_id = 7 AND status = 'paid' ORDER BY amount DESC LIMIT 3;
-- 결과: (7000), (7000), (7000)

-- 2) sargable 조건: 같은 3월 주문을 세는 두 가지 방법
CREATE INDEX idx_date ON orders (ordered_at);

EXPLAIN QUERY PLAN
SELECT COUNT(*) FROM orders WHERE strftime('%Y-%m', ordered_at) = '2026-03';
-- 결과: SCAN orders USING COVERING INDEX idx_date
--       ← 인덱스가 있어도 SCAN. 컬럼에 함수를 씌워서 인덱스의 정렬 순서를 이용한 범위 탐색을 못 한다 (인덱스 전체를 훑을 뿐)

EXPLAIN QUERY PLAN
SELECT COUNT(*) FROM orders WHERE ordered_at >= '2026-03-01' AND ordered_at < '2026-04-01';
-- 결과: SEARCH orders USING COVERING INDEX idx_date (ordered_at>? AND ordered_at<?)   ← 범위 탐색

SELECT COUNT(*) FROM orders WHERE strftime('%Y-%m', ordered_at) = '2026-03';
-- 결과: 93
SELECT COUNT(*) FROM orders WHERE ordered_at >= '2026-03-01' AND ordered_at < '2026-04-01';
-- 결과: 93    ← 결과는 같고 접근 방식만 다르다. 반열린 구간(>= 시작, < 다음 달 1일)은 월말 처리가 필요 없어 안전하다.

-- 3) 표현식 인덱스: 대소문자 무시 검색
--    email 은 'User7@Example.com' 처럼 섞여 저장돼 있어 LOWER() 로 비교해야 한다.
EXPLAIN QUERY PLAN
SELECT id FROM orders WHERE LOWER(email) = 'user7@example.com' ORDER BY id LIMIT 3;
-- 결과: SCAN orders

CREATE INDEX idx_email_lower ON orders (LOWER(email));
EXPLAIN QUERY PLAN
SELECT id FROM orders WHERE LOWER(email) = 'user7@example.com' ORDER BY id LIMIT 3;
-- 결과: SEARCH orders USING COVERING INDEX idx_email_lower (<expr>=?)
SELECT id FROM orders WHERE LOWER(email) = 'user7@example.com' ORDER BY id LIMIT 3;
-- 결과: (6), (56), (106)

-- 식을 똑같이 쓰지 않으면(예: 원본 email 로 비교) 인덱스를 못 쓴다. 대소문자가 다르므로 결과도 달라진다.
EXPLAIN QUERY PLAN
SELECT id FROM orders WHERE email = 'user7@example.com';
-- 결과: SCAN orders       ← 저장값은 'User7@Example.com' 이라 0건이기도 하다

-- 4) 부분 인덱스: 처리 대기(pending) 주문만 날짜순으로 자주 조회한다고 하자. 전체의 20% 만 인덱싱한다.
CREATE INDEX idx_pending ON orders (ordered_at) WHERE status = 'pending';

EXPLAIN QUERY PLAN
SELECT id FROM orders WHERE status = 'pending' AND ordered_at < '2026-02-01' ORDER BY ordered_at;
-- 결과: SEARCH orders USING COVERING INDEX idx_pending (ordered_at<?)
--       ← 쿼리의 status = 'pending' 이 인덱스 조건과 일치해 사용됨. ORDER BY 도 인덱스 순서로 해결(TEMP B-TREE 없음)
SELECT COUNT(*) AS cnt, MIN(ordered_at) AS first_day, MAX(ordered_at) AS last_day
FROM orders WHERE status = 'pending' AND ordered_at < '2026-02-01';
-- 결과: (18, 2026-01-02, 2026-01-28)

-- 조건이 다르면(status = 'paid') 이 인덱스는 쓸 수 없다 → 일반 날짜 인덱스로 대체된다.
EXPLAIN QUERY PLAN
SELECT id FROM orders WHERE status = 'paid' AND ordered_at < '2026-02-01';
-- 결과: SEARCH orders USING INDEX idx_date (ordered_at<?)
-- 참고: PostgreSQL 등은 준비된 문장(status = $1)의 "일반 계획"에서 값이 미정이라 부분 인덱스를 못 고를 수 있다.
--       부분 인덱스를 노리는 쿼리는 조건을 상수로 쓰는 편이 계획이 안정적이다. (DB·버전에 따라 다르므로 EXPLAIN 으로 확인)

-- 5) 인덱스는 공짜가 아니다: INSERT/UPDATE/DELETE 마다 모든 인덱스를 함께 갱신해야 한다.
SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'orders' ORDER BY name;
-- 결과: idx_cover, idx_cust, idx_date, idx_email_lower, idx_pending
--       ← idx_cust 는 idx_cover 의 앞부분(customer_id)과 겹친다. (customer_id) 만의 조회도 idx_cover 가 처리할 수 있으므로
--         idx_cust 는 중복 인덱스 후보다. 삭제 전에는 실제 쿼리 계획이 바뀌지 않는지 EXPLAIN 으로 확인한다.
DROP INDEX idx_cust;
EXPLAIN QUERY PLAN
SELECT COUNT(*) FROM orders WHERE customer_id = 7;
-- 결과: SEARCH orders USING COVERING INDEX idx_cover (customer_id=?)   ← idx_cust 없이도 잘 동작한다

-- 연습 문제
-- 1) 월별·고객별 '결제 완료(paid)' 금액을 자주 조회한다: WHERE status = 'paid' AND ordered_at >= ? AND ordered_at < ?
--    GROUP BY customer_id 로 SUM(amount) 를 구한다. 테이블을 읽지 않고 끝나도록 하는 복합 인덱스를 설계하고,
--    컬럼 순서를 그렇게 정한 이유(= 조건, 범위 조건, SELECT 전용 컬럼)를 설명하시오. EXPLAIN 으로 COVERING 여부를 확인하시오.
-- 2) 취소(cancelled) 주문은 전체의 10% 이고, 고객 서비스 팀이 "고객별 취소 주문 목록"만 자주 본다.
--    부분 인덱스로 만들고, (a) 어떤 WHERE 에서 쓰이고 안 쓰이는지 두 쿼리로 보이시오.
--    (b) MySQL 에는 부분 인덱스가 없다. 같은 효과를 내기 위한 우회 방법 하나를 생성 열을 이용해 쓰시오.
