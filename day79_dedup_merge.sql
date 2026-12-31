-- Day 79: 중복 레코드 탐지와 안전한 병합 (정규화 키, ROW_NUMBER, 대표 행 매핑, 외래 키 재연결, 정합성 검증, 재발 방지 인덱스)
-- 목표: 같은 사람이 대소문자·공백만 다르게 여러 번 가입한 고객 테이블에서 중복 그룹을 찾고,
--       대표 행 하나만 남기도록 병합하되 주문 금액 합계가 한 푼도 달라지지 않음을 검증한다.

-- 개념 설명
--   중복 제거는 DELETE 한 줄로 끝나지 않는다. 지워지는 행을 참조하는 자식 행(주문)이 고아가 되지 않게 먼저 옮겨야 한다.
--   안전한 순서
--     1) 정규화 키 만들기 : LOWER(TRIM(email)) 처럼 "같은 것으로 볼 기준" 을 하나의 식으로 정의한다.
--     2) 대표 행 정하기   : ROW_NUMBER() OVER (PARTITION BY 정규화 키 ORDER BY 우선순위) = 1 인 행이 생존자.
--                           (여기서는 가장 먼저 가입한 행, 동점이면 id 가 작은 행)
--     3) 매핑 테이블      : (dup_id → keep_id) 로 저장해 두면 이후 모든 단계가 같은 기준을 공유하고 사후 감사도 가능하다.
--     4) 자식 행 재연결   : UPDATE orders SET customer_id = keep_id ...
--     5) 속성 병합        : 대표 행의 빈 값(NULL)은 중복 행의 값으로 채운다 (COALESCE).
--     6) 중복 행 삭제 후 검증 : 금액 합계 불변, 고아 행 0 건, 중복 그룹 0 건.
--     7) 재발 방지        : 정규화 키에 UNIQUE 인덱스를 건다.
--   키 없이 완전히 같은 행이 겹친 로그 테이블은 rowid(내장 행 번호)로 "그룹당 하나만 남기기" 를 한다.
--   [방언 차이]
--     - SQLite 는 rowid 가 내장되어 있다. MySQL 에는 rowid 가 없으므로 AUTO_INCREMENT 대리 키(id)를 두고 같은 방식으로 쓴다.
--     - MySQL 은 DELETE 대상 테이블을 같은 문장의 서브쿼리에서 직접 읽을 수 없다(오류 1093).
--       DELETE ... WHERE id NOT IN (SELECT keep FROM (SELECT MIN(id) AS keep FROM t GROUP BY ...) AS x) 처럼 파생 테이블로 한 번 감싼다.
--       MySQL 은 다중 테이블 DELETE t1 FROM t1 JOIN t2 ... 문법도 지원한다.
--     - 식 기반 인덱스: SQLite 3.9+ 는 CREATE UNIQUE INDEX ... ON t (LOWER(TRIM(email))),
--       MySQL 8.0.13+ 는 괄호를 한 겹 더 씌워 CREATE UNIQUE INDEX ... ON t ((LOWER(TRIM(email)))) 로 쓴다.
--     - 윈도우 함수는 SQLite 3.25+, MySQL 8.0+ 에서 사용 가능하다.

DROP TABLE IF EXISTS click_log;
DROP TABLE IF EXISTS dup_map;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    id         INTEGER PRIMARY KEY,
    email      TEXT NOT NULL,
    name       TEXT NOT NULL,
    phone      TEXT,
    created_at TEXT NOT NULL
);

CREATE TABLE orders (
    order_id    INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES customers (id),
    amount      INTEGER NOT NULL
);

INSERT INTO customers VALUES
(1, 'kim@example.com',    '김민준', NULL,            '2026-01-05'),
(2, 'Kim@Example.com ',   '김민준', '010-1111-2222', '2026-03-10'),
(3, 'lee@example.com',    '이서연', '010-3333-4444', '2026-02-01'),
(4, 'park@example.com',   '박지후', NULL,            '2026-02-15'),
(5, ' PARK@example.com',  '박지후', NULL,            '2026-04-01'),
(6, 'PARK@EXAMPLE.COM',   '박지후', '010-5555-6666', '2026-05-20'),
(7, 'choi@example.com',   '최하윤', '010-7777-8888', '2026-06-01');

INSERT INTO orders VALUES
(101, 1, 10000), (102, 2, 25000), (103, 2, 5000),
(104, 3, 30000), (105, 4, 12000), (106, 5, 8000),
(107, 6, 40000), (108, 6, 3000),  (109, 7, 15000);

-- 1) 중복 그룹 탐지: 정규화 키로 묶어 2 건 이상인 그룹만 본다
SELECT LOWER(TRIM(email)) AS norm_email, COUNT(*) AS cnt, GROUP_CONCAT(id) AS ids
FROM customers
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1
ORDER BY norm_email;
-- 결과: (kim@example.com, 2, '1,2'), (park@example.com, 3, '4,5,6')

-- 2) 대표 행 선정: 정규화 키별로 가장 먼저 가입한 행이 rn = 1 (동점이면 id 가 작은 쪽)
SELECT id, LOWER(TRIM(email)) AS norm_email, created_at,
       ROW_NUMBER() OVER (PARTITION BY LOWER(TRIM(email)) ORDER BY created_at, id) AS rn
FROM customers
ORDER BY id;
-- 결과: (1, kim@example.com, 2026-01-05, 1), (2, kim@example.com, 2026-03-10, 2), (3, lee@example.com, 2026-02-01, 1),
--       (4, park@example.com, 2026-02-15, 1), (5, park@example.com, 2026-04-01, 2), (6, park@example.com, 2026-05-20, 3),
--       (7, choi@example.com, 2026-06-01, 1)

-- 3) 매핑 테이블 생성: 중복 행(dup_id) → 대표 행(keep_id)
--    FIRST_VALUE 로 같은 그룹의 대표 id 를 모든 행에 붙인 뒤, 자기 자신이 대표인 행은 제외한다.
CREATE TABLE dup_map AS
SELECT id AS dup_id, keep_id
FROM (
    SELECT id,
           FIRST_VALUE(id) OVER (PARTITION BY LOWER(TRIM(email)) ORDER BY created_at, id) AS keep_id
    FROM customers
)
WHERE id <> keep_id;

SELECT dup_id, keep_id FROM dup_map ORDER BY dup_id;
-- 결과: (2, 1), (5, 4), (6, 4)

-- 병합 전 기준값을 기록: 총 주문 금액과 고객 수
SELECT SUM(amount) AS total_amount, (SELECT COUNT(*) FROM customers) AS customer_cnt FROM orders;
-- 결과: (148000, 7)

-- 4) 자식 행 재연결: 중복 고객의 주문을 대표 고객으로 옮긴다
UPDATE orders
SET customer_id = (SELECT keep_id FROM dup_map WHERE dup_id = orders.customer_id)
WHERE customer_id IN (SELECT dup_id FROM dup_map);

-- 5) 속성 병합: 대표 행의 phone 이 비어 있으면 같은 그룹 중 가장 최근에 가입한 행의 값을 채운다
--    (그룹 안에서 phone 이 있는 행 중 created_at 이 가장 늦은 것)
UPDATE customers
SET phone = COALESCE(phone, (
    SELECT d.phone
    FROM customers d
    JOIN dup_map m ON m.dup_id = d.id
    WHERE m.keep_id = customers.id AND d.phone IS NOT NULL
    ORDER BY d.created_at DESC
    LIMIT 1))
WHERE id IN (SELECT keep_id FROM dup_map);

SELECT id, email, phone FROM customers WHERE id IN (1, 4) ORDER BY id;
-- 결과: (1, kim@example.com, 010-1111-2222), (4, park@example.com, 010-5555-6666)
-- 고객 1 은 중복 행(2)의 번호를, 고객 4 는 중복 행 중 최신이면서 번호가 있는 행(6)의 번호를 받았다.

-- 6) 중복 행 삭제 (자식 행을 모두 옮긴 뒤에만 삭제)
DELETE FROM customers WHERE id IN (SELECT dup_id FROM dup_map);

-- 7) 정합성 검증 세 가지
-- 7-1) 주문 금액 합계와 고객 수: 합계는 그대로이고 고객 수만 줄어야 한다
SELECT SUM(amount) AS total_amount, (SELECT COUNT(*) FROM customers) AS customer_cnt FROM orders;
-- 결과: (148000, 4)

-- 7-2) 고아 주문(존재하지 않는 고객을 가리키는 주문) 수
SELECT COUNT(*) AS orphan_cnt
FROM orders o
LEFT JOIN customers c ON c.id = o.customer_id
WHERE c.id IS NULL;
-- 결과: (0)

-- 7-3) 고객별 주문 건수와 금액 (병합 후)
SELECT c.id, c.name, COUNT(o.order_id) AS order_cnt, SUM(o.amount) AS amount
FROM customers c
JOIN orders o ON o.customer_id = c.id
GROUP BY c.id, c.name
ORDER BY c.id;
-- 결과: (1, 김민준, 3, 40000), (3, 이서연, 1, 30000), (4, 박지후, 4, 63000), (7, 최하윤, 1, 15000)

-- 8) 재발 방지: 정규화 키에 UNIQUE 식 인덱스를 건다 (병합 전에 만들면 기존 중복 때문에 생성 자체가 실패한다)
CREATE UNIQUE INDEX ux_customers_norm_email ON customers (LOWER(TRIM(email)));

-- 아래 문장은 UNIQUE 위반으로 거절된다 (대소문자·공백만 다른 같은 이메일)
-- INSERT INTO customers VALUES (8, '  LEE@example.com', '이서연', NULL, '2026-07-01');
--   -- 오류: UNIQUE constraint failed: index 'ux_customers_norm_email'

-- 정상 이메일은 들어간다
INSERT INTO customers VALUES (8, 'jung@example.com', '정우진', NULL, '2026-07-01');
SELECT COUNT(*) AS customer_cnt FROM customers;
-- 결과: (5)

-- 9) 키가 없는 로그 테이블의 완전 중복 제거: 그룹당 rowid 가 가장 작은 행만 남긴다
CREATE TABLE click_log (user_id INTEGER, page TEXT, clicked_at TEXT);
INSERT INTO click_log VALUES
(1, '/home',  '2026-12-01 10:00:00'),
(1, '/home',  '2026-12-01 10:00:00'),   -- 같은 클릭이 두 번 적재됨
(1, '/cart',  '2026-12-01 10:05:00'),
(2, '/home',  '2026-12-01 10:01:00'),
(2, '/home',  '2026-12-01 10:01:00'),
(2, '/home',  '2026-12-01 10:01:00');   -- 세 번 적재됨

SELECT COUNT(*) AS total_rows, (SELECT COUNT(*) FROM (SELECT DISTINCT user_id, page, clicked_at FROM click_log)) AS distinct_rows
FROM click_log;
-- 결과: (6, 3)

DELETE FROM click_log
WHERE rowid NOT IN (SELECT MIN(rowid) FROM click_log GROUP BY user_id, page, clicked_at);

SELECT user_id, page, clicked_at FROM click_log ORDER BY user_id, clicked_at;
-- 결과: (1, /home, 2026-12-01 10:00:00), (1, /cart, 2026-12-01 10:05:00), (2, /home, 2026-12-01 10:01:00)

-- 연습 문제
-- 1) 이메일이 같지 않아도 "이름 + 전화번호" 가 같으면 같은 사람으로 보는 2 차 중복 규칙을 추가하려 한다.
--    phone 이 NULL 이 아닌 고객 중 (name, phone) 이 같은 그룹을 찾는 쿼리를 작성하고, 위 3)~6) 과정을 이 규칙으로 일반화할 때
--    매핑이 연쇄(A→B, B→C)되면 어떤 문제가 생기는지 설명하시오. (힌트: 재귀 CTE 로 최종 대표를 따라가거나, 매핑을 한 번 더 적용한다)
-- 2) 5) 의 속성 병합은 phone 만 처리한다. 대표 행의 name 은 유지하되 "가장 최근 가입 행의 name" 으로 덮어쓰도록 UPDATE 를 바꿔 보시오.
--    또한 병합한 사실을 남기려 merge_log(keep_id, dup_id, merged_at) 테이블을 만들고, 6) 에서 삭제하기 전에 dup_map 을 INSERT ... SELECT 로 복사하시오.
