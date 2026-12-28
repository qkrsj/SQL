-- Day 76: 서브쿼리 재작성과 실행 계획 비교 (상관 서브쿼리 → 윈도우·집계 JOIN, NOT IN·NOT EXISTS·LEFT JOIN, EXPLAIN QUERY PLAN)
-- 목표: 결과가 같은 쿼리도 쓰는 방식에 따라 실행 방식이 달라진다는 것을 EXPLAIN 으로 확인하고,
--       상관 서브쿼리를 윈도우 함수·집계 JOIN 으로 바꾸는 법과 NOT IN 의 NULL 함정을 익힌다.

-- 개념 설명
--   상관 서브쿼리: 바깥 쿼리의 행마다 안쪽 쿼리가 (논리적으로) 다시 실행된다. 안쪽 조건 열에 인덱스가 있으면 빠르지만,
--     없으면 "바깥 행 수 x 안쪽 테이블 크기" 만큼 읽어 느려진다. (옵티마이저가 자동으로 풀어 주기도 하나 보장은 없다.)
--   재작성 방향
--     ① 그룹별 값(MAX·AVG)과 비교 → 윈도우 함수(AVG() OVER (PARTITION BY ...)) 로 한 번 훑어서 계산
--     ② 그룹별 최댓값 행 찾기 → ROW_NUMBER() = 1 또는 "그룹 집계 서브쿼리 JOIN"
--     ③ "없는 것" 찾기 → NOT EXISTS 또는 LEFT JOIN ... IS NULL
--   NOT IN 함정: 서브쿼리 결과에 NULL 이 하나라도 있으면 "x NOT IN (..., NULL)" 이 UNKNOWN 이 되어 결과가 0행이 된다.
--     NOT EXISTS 는 이 문제가 없다. (Day 22 의 심화: 이번에는 실행 계획까지 비교한다.)
--   동점 처리 차이: 1-A(= MAX 비교)는 같은 날짜가 둘이면 둘 다 나오고, 1-B(ROW_NUMBER)는 하나만 나온다.
--     "동점도 모두" 를 원하면 RANK() = 1 을 쓴다. 재작성은 결과가 정말 같은지 먼저 따져야 한다.
--   EXPLAIN QUERY PLAN: 쿼리를 실행하지 않고 계획만 보여 준다. 자주 보는 표현
--     SCAN 테이블 = 전체 읽기 / SEARCH ... USING INDEX = 인덱스로 찾기 / COVERING INDEX = 테이블을 안 읽고 인덱스만 사용
--     CORRELATED SCALAR SUBQUERY = 상관 서브쿼리 / CO-ROUTINE = 서브쿼리를 한 번 계산해 재사용 / USE TEMP B-TREE = 임시 정렬
--   [방언 차이] 계획 확인: SQLite EXPLAIN QUERY PLAN, MySQL EXPLAIN (또는 EXPLAIN ANALYZE), PostgreSQL EXPLAIN (ANALYZE).
--     계획 문구는 DBMS·버전마다 다르다. 아래 계획 주석은 SQLite 3.55 에서 실행한 예시이며 버전에 따라 조금 다를 수 있다.
--     윈도우 함수는 SQLite 3.25+, MySQL 8.0+, PostgreSQL 공통이다. MySQL 5.7 에서는 쓸 수 없어 JOIN 방식(1-C)을 쓴다.

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    id   INTEGER PRIMARY KEY,
    name TEXT NOT NULL
);

CREATE TABLE orders (
    order_id    INTEGER PRIMARY KEY,
    customer_id INTEGER,                      -- 일부러 NULL 허용(비회원 주문)
    order_date  TEXT NOT NULL,
    amount      INTEGER NOT NULL
);

INSERT INTO customers (id, name) VALUES
(1, '가온'), (2, '나래'), (3, '다온'), (4, '라온'), (5, '마루');

INSERT INTO orders (order_id, customer_id, order_date, amount) VALUES
(1, 1, '2026-01-05', 30000),
(2, 1, '2026-02-10', 50000),
(3, 1, '2026-03-15', 20000),
(4, 2, '2026-01-20', 40000),
(5, 2, '2026-03-02', 40000),
(6, 3, '2026-02-14', 90000),
(7, 4, '2026-03-30', 10000),
(8, NULL, '2026-03-31', 25000);

CREATE INDEX idx_orders_cust_date ON orders (customer_id, order_date);

-- 1) 고객별 가장 최근 주문 찾기 (결과는 세 방식 모두 같다)
-- 1-A) 상관 서브쿼리
SELECT c.name, o.order_date, o.amount
FROM customers c
JOIN orders o ON o.customer_id = c.id
WHERE o.order_date = (SELECT MAX(o2.order_date) FROM orders o2 WHERE o2.customer_id = c.id)
ORDER BY c.id;
-- 결과: (가온, 2026-03-15, 20000)
--       (나래, 2026-03-02, 40000)
--       (다온, 2026-02-14, 90000)
--       (라온, 2026-03-30, 10000)

-- 1-B) 윈도우 함수 (ROW_NUMBER)
SELECT name, order_date, amount
FROM (
    SELECT c.id, c.name, o.order_date, o.amount,
           ROW_NUMBER() OVER (PARTITION BY c.id ORDER BY o.order_date DESC) AS rn
    FROM customers c
    JOIN orders o ON o.customer_id = c.id
)
WHERE rn = 1
ORDER BY id;
-- 결과: 1-A 와 같은 4행  ※ MySQL·PostgreSQL 은 FROM 절 서브쿼리에 별칭(예: ) t)이 필요하다.

-- 1-C) 그룹 집계 서브쿼리 JOIN
SELECT c.name, o.order_date, o.amount
FROM customers c
JOIN (SELECT customer_id, MAX(order_date) AS last_date
      FROM orders GROUP BY customer_id) m ON m.customer_id = c.id
JOIN orders o ON o.customer_id = m.customer_id AND o.order_date = m.last_date
ORDER BY c.id;
-- 결과: 1-A 와 같은 4행

-- 2) 계획 비교: 1-A 와 1-C 앞에 EXPLAIN QUERY PLAN 을 붙여 실행한다.
EXPLAIN QUERY PLAN
SELECT c.name, o.order_date, o.amount
FROM customers c
JOIN orders o ON o.customer_id = c.id
WHERE o.order_date = (SELECT MAX(o2.order_date) FROM orders o2 WHERE o2.customer_id = c.id)
ORDER BY c.id;
-- 계획(detail 열, SQLite 3.55 기준):
--   SCAN o
--   SEARCH c USING INTEGER PRIMARY KEY (rowid=?)
--   CORRELATED SCALAR SUBQUERY 1
--     SEARCH o2 USING COVERING INDEX idx_orders_cust_date (customer_id=?)
--   USE TEMP B-TREE FOR ORDER BY
--   ※ 서브쿼리가 customer_id 로 인덱스를 탄다 → 인덱스가 없다면 이 줄이 SCAN o2 가 되어 행마다 전체를 읽는다.
EXPLAIN QUERY PLAN
SELECT c.name, o.order_date, o.amount
FROM customers c
JOIN (SELECT customer_id, MAX(order_date) AS last_date
      FROM orders GROUP BY customer_id) m ON m.customer_id = c.id
JOIN orders o ON o.customer_id = m.customer_id AND o.order_date = m.last_date
ORDER BY c.id;
-- 계획(SQLite 3.55 기준):
--   CO-ROUTINE m
--     SCAN orders USING COVERING INDEX idx_orders_cust_date
--   SCAN m
--   SEARCH c USING INTEGER PRIMARY KEY (rowid=?)
--   SEARCH o USING INDEX idx_orders_cust_date (customer_id=? AND order_date=?)
--   USE TEMP B-TREE FOR ORDER BY
--   ※ 집계는 인덱스를 한 번만 훑어 끝내고, 원본 행은 (customer_id, order_date) 두 열로 정확히 찾는다.

-- 3) 주문이 한 건도 없는 고객 찾기 — 같은 질문, 다른 답
--    orders 에는 customer_id 가 NULL 인 비회원 주문(order_id 8)이 있다.
-- 3-A) NOT IN : NULL 때문에 빈 결과
SELECT name FROM customers WHERE id NOT IN (SELECT customer_id FROM orders) ORDER BY id;
-- 결과: (없음, 0행)   ← 마루가 나와야 하지만 NULL 한 건 때문에 전부 UNKNOWN 이 된다.
-- 3-B) NOT EXISTS
SELECT name FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.id)
ORDER BY id;
-- 결과: (마루)
-- 3-C) LEFT JOIN ... IS NULL
SELECT c.name FROM customers c
LEFT JOIN orders o ON o.customer_id = c.id
WHERE o.order_id IS NULL
ORDER BY c.id;
-- 결과: (마루)
-- 3-D) NOT IN 을 꼭 쓴다면 서브쿼리에서 NULL 을 제거
SELECT name FROM customers
WHERE id NOT IN (SELECT customer_id FROM orders WHERE customer_id IS NOT NULL)
ORDER BY id;
-- 결과: (마루)
EXPLAIN QUERY PLAN
SELECT name FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.id);
-- 계획(SQLite 3.55 기준):
--   SCAN c
--   CORRELATED SCALAR SUBQUERY 1
--     SEARCH o USING COVERING INDEX idx_orders_cust_date (customer_id=?)
--   ※ 고객 1행당 인덱스에서 첫 항목만 확인하고 멈춘다(존재 여부만 필요하므로).

-- 4) 자기 고객의 평균보다 큰 주문 찾기 — 상관 서브쿼리 vs 윈도우 함수
-- 4-A) 상관 서브쿼리: 주문 행마다 AVG 를 다시 계산
SELECT c.name, o.order_id, o.amount
FROM customers c
JOIN orders o ON o.customer_id = c.id
WHERE o.amount > (SELECT AVG(o2.amount) FROM orders o2 WHERE o2.customer_id = c.id)
ORDER BY o.order_id;
-- 결과: (가온, 2, 50000)
--   ※ 가온의 평균은 (30000+50000+20000)/3 ≈ 33333.3. 나래는 두 주문이 같아서(평균 40000) 평균보다 "큰" 주문이 없다.
-- 4-B) 윈도우 함수: 고객별 평균을 한 번에 계산해 각 행에 붙임
SELECT name, order_id, amount
FROM (
    SELECT c.name, o.order_id, o.amount,
           AVG(o.amount) OVER (PARTITION BY o.customer_id) AS avg_amt
    FROM customers c
    JOIN orders o ON o.customer_id = c.id
)
WHERE amount > avg_amt
ORDER BY order_id;
-- 결과: (가온, 2, 50000)  ← 4-A 와 같다
--   ※ 4-A 는 인덱스가 있으면 빠르지만 행마다 서브쿼리가 돌고, 4-B 는 테이블을 한 번 읽고 파티션별로 계산한다.
--      데이터가 커지면 실제 시간은 EXPLAIN ANALYZE(MySQL·PostgreSQL)로 재어 보고 고른다. 짧은 쪽이 항상 빠른 것은 아니다.

-- 연습 문제
-- 1) 고객별로 "금액이 가장 큰 주문"(동점이면 모두)을 구하는 쿼리를 ① NOT EXISTS(더 큰 금액이 없는 주문) 와
--    ② RANK() OVER (PARTITION BY ... ORDER BY amount DESC) = 1 두 가지로 작성하고, 결과가 같은지 확인하시오.
--    (힌트: 나래는 40000 이 두 건이므로 둘 다 나와야 한다. ROW_NUMBER 로 바꾸면 어떻게 달라지는가?)
-- 2) orders 의 idx_orders_cust_date 를 DROP INDEX 한 뒤 2) 의 두 EXPLAIN QUERY PLAN 을 다시 실행해
--    서브쿼리 줄이 SEARCH 에서 SCAN 으로 바뀌는지(또는 자동 인덱스가 생기는지) 관찰하고, 이유를 주석으로 적으시오.
--    그다음 CREATE INDEX 로 되돌려 계획이 복구되는지 확인한다.
