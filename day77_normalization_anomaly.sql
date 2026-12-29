-- Day 77: 정규화와 이상 현상 (함수 종속, 갱신·삭제·삽입 이상, 3NF 분해, 무손실 복원 검증)
-- 목표: 한 표에 모든 것을 몰아 넣을 때 생기는 이상 현상을 직접 재현하고, 쿼리로 함수 종속 위반을 찾아내며,
--       표를 3정규형으로 분해한 뒤 JOIN 으로 원본을 정확히 복원할 수 있는지(무손실) EXCEPT 로 검증한다.

-- 개념 설명
--   함수 종속(A → B): A 값이 정해지면 B 값이 하나로 정해진다. 예) 고객번호 → 고객이름, 도시 / 상품번호 → 상품명, 단가
--   이상 현상(anomaly): 같은 사실이 여러 행에 중복 저장될 때 생기는 문제
--     ① 갱신 이상: 중복된 값 중 일부만 고쳐서 모순된 데이터가 생긴다.
--     ② 삭제 이상: 주문 행을 지웠더니 그 행에만 있던 고객·상품 정보까지 사라진다.
--     ③ 삽입 이상: 아직 주문이 없는 신규 상품은, 주문번호가 기본 키의 일부라 넣을 곳이 없다.
--   정규화 방향
--     1NF: 한 칸에 값 하나(반복 그룹·콤마 목록 금지)
--     2NF: 기본 키의 "일부"에만 종속된 열을 분리 (키가 (order_id, prod_id) 일 때 prod_name 은 prod_id 에만 종속)
--     3NF: 키가 아닌 열에 종속된 열을 분리 (이행 종속: order_id → cust_id → cust_city)
--   분해가 올바른지 확인: 분해한 표들을 JOIN 한 결과가 원본과 "같은 행 집합"이어야 한다(무손실 분해).
--     A EXCEPT B 와 B EXCEPT A 가 둘 다 0행이면 같은 집합이다.
--   함수 종속 위반 찾기: "A 하나에 B 값이 둘 이상" 이면 A → B 가 깨진 것이다.
--     SELECT A FROM t GROUP BY A HAVING COUNT(DISTINCT B) > 1;
--   주의: 정규화는 읽기 시 JOIN 비용을 늘리는 대신 쓰기 정합성을 얻는 거래다. 분석용 표는 일부러 비정규화하기도 한다.
--         또한 "주문 시점 가격"처럼 과거 값을 보존해야 하는 열은 상품 단가와 별개로 주문 상세에 저장한다(아래 연습 문제).
--   [방언 차이] 트랜잭션 시작: SQLite·PostgreSQL 은 BEGIN, MySQL 은 START TRANSACTION(BEGIN 도 가능). ROLLBACK 은 공통이다.
--     EXCEPT 는 SQLite·PostgreSQL 공통, MySQL 은 8.0.31 부터 지원한다(그 이전은 LEFT JOIN ... IS NULL 로 대체).
--     SQLite 는 외래 키가 기본 꺼져 있어 PRAGMA foreign_keys = ON; 이 필요하다(MySQL·PostgreSQL 은 항상 켜짐).

PRAGMA foreign_keys = ON;   -- SQLite 전용 (다른 DBMS 에서는 이 줄을 지운다)

DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS order_flat;

-- 1) 모든 것을 한 표에 담은 비정규 주문 표 (기본 키: order_id + prod_id)
CREATE TABLE order_flat (
    order_id   INTEGER NOT NULL,
    order_date TEXT    NOT NULL,
    cust_id    INTEGER NOT NULL,
    cust_name  TEXT    NOT NULL,
    cust_city  TEXT    NOT NULL,
    prod_id    INTEGER NOT NULL,
    prod_name  TEXT    NOT NULL,
    unit_price INTEGER NOT NULL,
    qty        INTEGER NOT NULL,
    PRIMARY KEY (order_id, prod_id)
);

INSERT INTO order_flat VALUES
(1, '2026-12-01', 1, '가온', '서울', 10, '키보드',  50000, 1),
(1, '2026-12-01', 1, '가온', '서울', 20, '마우스',  20000, 2),
(2, '2026-12-02', 2, '나래', '부산', 10, '키보드',  50000, 2),
(3, '2026-12-03', 1, '가온', '서울', 30, '모니터', 200000, 1),
(4, '2026-12-04', 3, '다온', '대구', 20, '마우스',  20000, 3),
(5, '2026-12-05', 2, '나래', '부산', 30, '모니터', 200000, 1);

-- 1-A) 갱신 이상 재현: 가온의 이사(서울 → 인천)를 반영하려다 한 행만 고친 상황
BEGIN;
UPDATE order_flat SET cust_city = '인천' WHERE order_id = 3;   -- 가온의 행은 3개인데 1개만 수정됨

-- 함수 종속 cust_id → cust_city 위반 탐지
SELECT cust_id, COUNT(DISTINCT cust_city) AS city_cnt
FROM order_flat
GROUP BY cust_id
HAVING COUNT(DISTINCT cust_city) > 1;
-- 결과: (1, 2)  ← 고객 1(가온)의 도시가 서울·인천 두 가지로 모순된다

ROLLBACK;   -- 실험이므로 되돌린다

-- 1-B) 삭제 이상 재현: 다온의 유일한 주문(4번)을 취소하면 고객 다온의 정보도 함께 사라진다
BEGIN;
DELETE FROM order_flat WHERE order_id = 4;

SELECT COUNT(*) AS cust3_rows FROM order_flat WHERE cust_id = 3;
-- 결과: (0)  ← 다온이라는 고객이 존재했다는 사실 자체가 없어졌다
ROLLBACK;

-- 1-C) 삽입 이상: 신규 상품 (40, '키패드', 30000)은 주문이 없어 order_id 를 채울 수 없다.
--      order_id 가 NOT NULL(기본 키 일부)이라 INSERT INTO order_flat 로는 넣을 방법이 없다. (가짜 주문번호를 쓰면 오염된다)

-- 2) 정규화: 사실 하나를 한 곳에만 저장하도록 4개 표로 분해 (3NF)
CREATE TABLE customers (
    cust_id   INTEGER PRIMARY KEY,
    cust_name TEXT NOT NULL,
    cust_city TEXT NOT NULL
);
CREATE TABLE products (
    prod_id    INTEGER PRIMARY KEY,
    prod_name  TEXT    NOT NULL,
    unit_price INTEGER NOT NULL
);
CREATE TABLE orders (
    order_id   INTEGER PRIMARY KEY,
    order_date TEXT    NOT NULL,
    cust_id    INTEGER NOT NULL REFERENCES customers(cust_id)
);
CREATE TABLE order_items (
    order_id INTEGER NOT NULL REFERENCES orders(order_id),
    prod_id  INTEGER NOT NULL REFERENCES products(prod_id),
    qty      INTEGER NOT NULL CHECK (qty > 0),
    PRIMARY KEY (order_id, prod_id)
);

-- 원본에서 중복을 제거(DISTINCT)하며 옮겨 담는다
INSERT INTO customers   SELECT DISTINCT cust_id, cust_name, cust_city FROM order_flat;
INSERT INTO products    SELECT DISTINCT prod_id, prod_name, unit_price FROM order_flat;
INSERT INTO orders      SELECT DISTINCT order_id, order_date, cust_id  FROM order_flat;
INSERT INTO order_items SELECT order_id, prod_id, qty FROM order_flat;

SELECT (SELECT COUNT(*) FROM customers)   AS customers,
       (SELECT COUNT(*) FROM products)    AS products,
       (SELECT COUNT(*) FROM orders)      AS orders,
       (SELECT COUNT(*) FROM order_items) AS items;
-- 결과: (3, 3, 5, 6)  ← 고객·상품 정보가 각각 한 번씩만 저장되었다 (원본은 6행에 중복 저장)

-- 3) 무손실 분해 검증: JOIN 으로 복원한 결과와 원본을 양방향 EXCEPT 로 비교
WITH restored AS (
    SELECT o.order_id, o.order_date, c.cust_id, c.cust_name, c.cust_city,
           p.prod_id, p.prod_name, p.unit_price, i.qty
    FROM order_items i
    JOIN orders    o ON o.order_id = i.order_id
    JOIN customers c ON c.cust_id  = o.cust_id
    JOIN products  p ON p.prod_id  = i.prod_id
)
SELECT 'flat 에만 있음' AS side, COUNT(*) AS cnt
FROM (SELECT * FROM order_flat EXCEPT SELECT * FROM restored)
UNION ALL
SELECT 'restored 에만 있음', COUNT(*)
FROM (SELECT * FROM restored EXCEPT SELECT * FROM order_flat);
-- 결과: ('flat 에만 있음', 0), ('restored 에만 있음', 0)  ← 양쪽 모두 0행이므로 정보 손실이 없다

-- 4) 이상 현상이 사라졌는지 확인
-- 4-A) 갱신: 가온의 도시를 고치는 UPDATE 는 단 한 행이고, 모든 주문에 자동으로 반영된다
BEGIN;
UPDATE customers SET cust_city = '인천' WHERE cust_id = 1;

SELECT o.order_id, c.cust_name, c.cust_city
FROM orders o JOIN customers c ON c.cust_id = o.cust_id
WHERE c.cust_id = 1
ORDER BY o.order_id;
-- 결과: (1, 가온, 인천), (3, 가온, 인천)  ← 모순이 생길 수 없다
ROLLBACK;

-- 4-B) 삽입: 주문이 없는 신규 상품도 products 에 바로 넣을 수 있다
BEGIN;
INSERT INTO products VALUES (40, '키패드', 30000);

SELECT p.prod_name, COALESCE(SUM(i.qty), 0) AS sold_qty
FROM products p LEFT JOIN order_items i ON i.prod_id = p.prod_id
GROUP BY p.prod_id, p.prod_name
ORDER BY p.prod_id;
-- 결과: (키보드, 3), (마우스, 5), (모니터, 2), (키패드, 0)
ROLLBACK;

-- 4-C) 삭제: 다온의 주문 상세와 주문을 지워도 고객 정보는 남는다
BEGIN;
DELETE FROM order_items WHERE order_id = 4;
DELETE FROM orders      WHERE order_id = 4;

SELECT cust_name FROM customers WHERE cust_id = 3;
-- 결과: (다온)
ROLLBACK;

-- 4-D) 외래 키가 잘못된 데이터를 막는다: 없는 고객 99 의 주문은 입력할 수 없다 (SQLite 는 foreign_keys=ON 일 때)
--   INSERT INTO orders VALUES (6, '2026-12-06', 99);   -- 오류: FOREIGN KEY constraint failed

-- 5) 정규화한 뒤의 분석 쿼리: 고객별 매출과 전체 대비 비중
SELECT c.cust_name,
       SUM(p.unit_price * i.qty) AS revenue,
       ROUND(100.0 * SUM(p.unit_price * i.qty) / SUM(SUM(p.unit_price * i.qty)) OVER (), 1) AS pct
FROM order_items i
JOIN orders    o ON o.order_id = i.order_id
JOIN customers c ON c.cust_id  = o.cust_id
JOIN products  p ON p.prod_id  = i.prod_id
GROUP BY c.cust_id, c.cust_name
ORDER BY revenue DESC;
-- 결과: (나래, 300000, 46.2), (가온, 290000, 44.6), (다온, 60000, 9.2)

-- 연습 문제
-- 1) products 에 category(분류)와 category_manager(분류 담당자) 열이 추가되었다고 하자.
--    category → category_manager 이므로 이행 종속이 생긴다. products 를 3NF 로 분해하는 DDL 과
--    기존 데이터를 옮기는 INSERT ... SELECT 를 작성하고, 1-A 의 HAVING COUNT(DISTINCT ...) > 1 방식으로
--    "한 분류에 담당자가 둘 이상인" 위반 행을 찾는 쿼리를 작성하시오.
-- 2) 현재 구조에서는 상품 단가를 올리면 과거 주문의 매출 금액도 함께 바뀐다. order_items 에 unit_price(주문 시점 가격)
--    열을 추가해 products.unit_price 로 초기화하고, 5) 쿼리를 order_items.unit_price 기준으로 고쳐 보시오.
--    이것이 정규화 위반(중복 저장)인지, 정당한 설계인지 "값이 바뀔 수 있는가"의 관점으로 주석에 설명하시오.
