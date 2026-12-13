-- Day 61: JOIN 후 합계가 부풀려지는 문제 (팬아웃)
-- 목표: 1:N 테이블을 여러 개 조인하면 행이 곱해지는 이유를 이해하고, 먼저 집계한 뒤 조인해서 정확한 합계를 구한다.

-- 개념 설명
--   주문 하나에 상품이 3개, 결제가 2건이면, 두 테이블을 주문에 함께 조인한 결과는 3 x 2 = 6행이 된다.
--   이 상태에서 SUM 을 하면 상품 금액은 2배, 결제 금액은 3배로 부풀려진다. 이런 현상을 '팬아웃(fan-out)'이라고 한다.
--   오류가 나지 않고 숫자만 틀리기 때문에 놓치기 쉽다.
--   해결 방법: 1:N 테이블을 각각 주문 단위(1행)로 먼저 집계(CTE, 서브쿼리)한 다음 조인한다.
--   SUM(DISTINCT 금액)은 해결책이 아니다. 금액이 같은 서로 다른 행까지 하나로 합쳐 버린다.

DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    order_id      INTEGER PRIMARY KEY,
    customer_name TEXT    NOT NULL,   -- 고객 이름
    shipping_fee  INTEGER NOT NULL    -- 배송비 (주문당 1번)
);

CREATE TABLE order_items (
    item_id  INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL,
    product  TEXT    NOT NULL,        -- 상품명
    quantity INTEGER NOT NULL,        -- 수량
    price    INTEGER NOT NULL         -- 단가
);

CREATE TABLE payments (
    payment_id INTEGER PRIMARY KEY,
    order_id   INTEGER NOT NULL,
    amount     INTEGER NOT NULL       -- 결제 금액 (한 주문을 나눠 결제할 수 있음)
);

INSERT INTO orders (order_id, customer_name, shipping_fee) VALUES
    (1, '김민수', 3000),
    (2, '이서연', 3000),
    (3, '박지훈', 0),
    (4, '최유나', 3000);

INSERT INTO order_items (item_id, order_id, product, quantity, price) VALUES
    (1, 1, '키보드', 1, 30000),
    (2, 1, '마우스', 2, 10000),
    (3, 2, '모니터', 1, 200000),
    (4, 3, '노트',   5, 2000),
    (5, 3, '펜',     10, 1000),
    (6, 3, '파일',   5, 2000),
    (7, 4, '헤드셋', 1, 40000);

INSERT INTO payments (payment_id, order_id, amount) VALUES
    (1, 1, 53000),
    (2, 2, 100000),
    (3, 2, 103000),
    (4, 3, 15000),
    (5, 3, 15000);    -- 4번 주문은 아직 결제 전

-- 1) 행이 곱해지는 모습 확인: 3번 주문은 상품 3개 x 결제 2건 = 6행
SELECT o.order_id, i.product, i.quantity * i.price AS item_total, p.payment_id, p.amount
FROM orders o
JOIN order_items i ON i.order_id = o.order_id
JOIN payments p    ON p.order_id = o.order_id
WHERE o.order_id = 3
ORDER BY i.item_id, p.payment_id;

-- 2) 잘못된 집계: 두 테이블을 바로 조인해서 SUM (상품 합계와 결제 합계가 부풀려짐)
SELECT o.order_id,
       SUM(i.quantity * i.price) AS wrong_item_total,
       SUM(p.amount)             AS wrong_paid_total
FROM orders o
LEFT JOIN order_items i ON i.order_id = o.order_id
LEFT JOIN payments p    ON p.order_id = o.order_id
GROUP BY o.order_id
ORDER BY o.order_id;

-- 3) 올바른 집계: 각각 주문 단위로 먼저 합친 뒤 조인
WITH item_sum AS (
    SELECT order_id, SUM(quantity * price) AS item_total
    FROM order_items
    GROUP BY order_id
),
pay_sum AS (
    SELECT order_id, SUM(amount) AS paid_total
    FROM payments
    GROUP BY order_id
)
SELECT o.order_id,
       o.customer_name,
       COALESCE(i.item_total, 0)                  AS item_total,
       o.shipping_fee,
       COALESCE(p.paid_total, 0)                  AS paid_total,
       COALESCE(i.item_total, 0) + o.shipping_fee
           - COALESCE(p.paid_total, 0)            AS unpaid
FROM orders o
LEFT JOIN item_sum i ON i.order_id = o.order_id
LEFT JOIN pay_sum  p ON p.order_id = o.order_id
ORDER BY o.order_id;

-- 4) '1' 쪽 컬럼도 부풀려진다: 배송비는 상품 행 수만큼 반복해서 더해진다
SELECT SUM(o.shipping_fee) AS wrong_shipping_total
FROM orders o
JOIN order_items i ON i.order_id = o.order_id;

SELECT SUM(shipping_fee) AS shipping_total   -- 올바른 값: orders 만 집계
FROM orders;

-- 5) SUM(DISTINCT) 함정: 3번 주문의 15000원 결제 2건이 1건으로 취급됨
SELECT order_id,
       SUM(DISTINCT amount) AS distinct_sum,
       SUM(amount)          AS real_sum
FROM payments
WHERE order_id = 3
GROUP BY order_id;

-- 6) 점검 습관: 조인 후 행 수와 주문 수를 비교한다 (다르면 SUM 주의)
SELECT COUNT(*)                   AS joined_rows,
       COUNT(DISTINCT o.order_id) AS order_count
FROM orders o
JOIN order_items i ON i.order_id = o.order_id;

-- 연습 문제
--   1) 3번 쿼리를 CTE 대신 SELECT 절의 스칼라 서브쿼리로 바꿔 작성해 보세요.
--   2) 고객 이름별 총 상품 금액과 총 결제 금액을 팬아웃 없이 구해 보세요.
