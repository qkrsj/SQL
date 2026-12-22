-- Day 70: 실행 계획 읽기와 복합 인덱스 설계 (EXPLAIN, 컬럼 순서, 커버링 인덱스)
-- 목표: EXPLAIN 으로 쿼리가 인덱스를 타는지 확인하고, 복합 인덱스의 컬럼 순서와 커버링 인덱스가 성능에 미치는 영향을 이해한다.

-- 개념 설명
--   EXPLAIN        : 쿼리를 실행하지 않고 DB 가 선택한 "실행 계획"을 보여 준다.
--                    MySQL  : EXPLAIN SELECT ...             (type, key, rows, Extra 열을 본다)
--                    SQLite : EXPLAIN QUERY PLAN SELECT ...  (SCAN = 전체 읽기, SEARCH = 인덱스 사용)
--                    아래 결과 주석은 SQLite 3.35 기준이며, MySQL 에서는 출력 형식이 다르다.
--   복합 인덱스    : 여러 열을 묶은 인덱스. 왼쪽 열부터 차례로만 사용할 수 있다. (leftmost prefix)
--                    INDEX (a, b, c) 는 a / a,b / a,b,c 조건에는 쓰이지만 b 만, c 만 조건이면 쓰이기 어렵다.
--   컬럼 순서 원칙 : 등호(=) 조건 열을 앞에, 범위(>, BETWEEN) 조건 열을 뒤에 둔다.
--                    범위 조건 열 뒤의 열은 검색 범위를 좁히는 데 쓰이지 못한다.
--   커버링 인덱스  : 쿼리에 필요한 모든 열이 인덱스 안에 있어 테이블을 읽지 않고 끝나는 경우.
--                    SQLite 는 "USING COVERING INDEX", MySQL 은 Extra 에 "Using index" 로 표시된다.
--   인덱스 무력화  : 인덱스 열에 함수를 씌우거나(WHERE strftime(...) = ...) 앞부분 와일드카드(LIKE '%abc')를 쓰면 못 탄다.
--   인덱스는 INSERT/UPDATE 를 느리게 하고 저장 공간을 쓰므로 "자주 쓰는 조회 패턴"에만 만든다.

DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    id          INTEGER PRIMARY KEY,
    customer_id INTEGER     NOT NULL,
    status      VARCHAR(10) NOT NULL,
    order_date  DATE        NOT NULL,
    amount      INTEGER     NOT NULL
);

-- 재귀 CTE 로 2,000건 생성 (고객 1~50, 상태 4종, 2026-01-01 부터 약 200일)
INSERT INTO orders (id, customer_id, status, order_date, amount)
WITH RECURSIVE seq(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 2000
)
SELECT
    n,
    (n * 7) % 50 + 1,
    CASE n % 4 WHEN 0 THEN 'PAID' WHEN 1 THEN 'SHIPPED' WHEN 2 THEN 'DONE' ELSE 'CANCEL' END,
    DATE('2026-01-01', '+' || (n % 200) || ' days'),
    (n % 10 + 1) * 1000
FROM seq;

-- 확인: 총 건수
SELECT COUNT(*) AS cnt FROM orders;
-- 결과: cnt = 2000

-- 1) 인덱스가 없을 때: 테이블 전체를 읽는다.
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE customer_id = 7 AND status = 'PAID';
-- 결과: SCAN orders

-- 2) 단일 열 인덱스 두 개: 하나만 골라 쓴다.
CREATE INDEX idx_customer ON orders (customer_id);
CREATE INDEX idx_status   ON orders (status);
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE customer_id = 7 AND status = 'PAID';
-- 결과: SEARCH orders USING INDEX idx_customer (customer_id=?)
--       (선택도가 좋은 customer_id 인덱스로 좁힌 뒤 status 는 행을 읽으며 걸러낸다. MySQL 은 index_merge 를 쓰기도 한다.)

-- 3) 복합 인덱스 (등호 + 등호): 두 조건을 모두 인덱스에서 해결한다.
CREATE INDEX idx_cust_status ON orders (customer_id, status);
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE customer_id = 7 AND status = 'PAID';
-- 결과: SEARCH orders USING INDEX idx_cust_status (customer_id=? AND status=?)

-- 4) 왼쪽 열 없이 두 번째 열만 조건: 복합 인덱스를 못 쓴다. (status 단일 인덱스가 대신 쓰인다)
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE status = 'PAID';
-- 결과: SEARCH orders USING INDEX idx_status (status=?)
--       만약 idx_status 가 없었다면 SCAN 이 된다. (leftmost prefix 규칙)

-- 5) 컬럼 순서: 등호 열 → 범위 열
--    조건: customer_id = 7 (등호), order_date 범위. (customer_id, order_date) 순서가 맞다.
CREATE INDEX idx_cust_date ON orders (customer_id, order_date);
EXPLAIN QUERY PLAN
SELECT * FROM orders
WHERE customer_id = 7 AND order_date BETWEEN '2026-02-01' AND '2026-02-28';
-- 결과: SEARCH orders USING INDEX idx_cust_date (customer_id=? AND order_date>? AND order_date<?)
--       등호 열이 앞이라 두 조건 모두 검색 범위를 좁히는 데 쓰인다.

-- 6) 커버링 인덱스: SELECT 하는 열이 모두 인덱스에 있으면 테이블을 읽지 않는다.
--    (customer_id, order_date) 인덱스에는 id(기본 키)도 포함되므로 아래는 인덱스만으로 끝난다.
EXPLAIN QUERY PLAN
SELECT customer_id, order_date
FROM orders
WHERE customer_id = 7 AND order_date >= '2026-02-01';
-- 결과: SEARCH orders USING COVERING INDEX idx_cust_date (customer_id=? AND order_date>?)

-- 7) 열을 하나 더 가져오면(amount) 커버링이 깨진다. 인덱스에 amount 를 추가해 다시 커버링으로 만든다.
EXPLAIN QUERY PLAN
SELECT customer_id, order_date, amount
FROM orders
WHERE customer_id = 7 AND order_date >= '2026-02-01';
-- 결과: SEARCH orders USING INDEX idx_cust_date (customer_id=? AND order_date>?)   ← COVERING 아님

CREATE INDEX idx_cust_date_amt ON orders (customer_id, order_date, amount);
DROP INDEX idx_cust_date;  -- 접두사가 같은 인덱스는 중복이므로 정리 (idx_cust_date_amt 가 대신한다)
EXPLAIN QUERY PLAN
SELECT customer_id, order_date, amount
FROM orders
WHERE customer_id = 7 AND order_date >= '2026-02-01';
-- 결과: SEARCH orders USING COVERING INDEX idx_cust_date_amt (customer_id=? AND order_date>?)

-- 8) 인덱스 열에 함수를 씌우면 인덱스를 못 쓴다 → 범위 조건으로 바꿔 쓴다.
EXPLAIN QUERY PLAN
SELECT COUNT(*) FROM orders
WHERE customer_id = 7 AND STRFTIME('%Y-%m', order_date) = '2026-02';
-- 결과: SEARCH orders USING COVERING INDEX idx_cust_date_amt (customer_id=?)
--       customer_id 까지만 쓰이고 날짜는 모든 행에 함수를 적용해 걸러낸다.
EXPLAIN QUERY PLAN
SELECT COUNT(*) FROM orders
WHERE customer_id = 7 AND order_date >= '2026-02-01' AND order_date < '2026-03-01';
-- 결과: SEARCH orders USING COVERING INDEX idx_cust_date_amt (customer_id=? AND order_date>? AND order_date<?)

-- 9) 실제 결과 확인: 두 쿼리는 같은 값을 돌려준다.
SELECT COUNT(*) AS cnt FROM orders
WHERE customer_id = 7 AND order_date >= '2026-02-01' AND order_date < '2026-03-01';
-- 결과: cnt = 10

-- 연습 문제
-- 1) 아래 쿼리를 가장 효율적으로 처리하는 복합 인덱스를 설계하고 EXPLAIN 으로 확인하세요.
--      SELECT order_date, SUM(amount) FROM orders
--      WHERE status = 'DONE' AND order_date >= '2026-03-01'
--      GROUP BY order_date;
--    (힌트: 등호 열 → 범위/그룹 열 → 집계 열 순서. 커버링이 되는지 확인)
-- 2) idx_customer, idx_status 중 idx_cust_status 가 있으면 필요 없어지는 인덱스는 무엇인가요?
--    그 이유를 leftmost prefix 규칙으로 설명하고, 삭제 후 EXPLAIN 결과가 바뀌는지 확인하세요.

-- 정답 예시
-- 1) CREATE INDEX idx_status_date_amt ON orders (status, order_date, amount);
--    결과: SEARCH orders USING COVERING INDEX idx_status_date_amt (status=? AND order_date>?)
-- 2) idx_customer. (customer_id) 는 (customer_id, status) 의 왼쪽 접두사라 완전히 대체된다.
--    idx_status 는 status 가 왼쪽 첫 열이 아니므로 복합 인덱스로 대체할 수 없다.
