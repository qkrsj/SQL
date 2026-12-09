-- Day 57: 두 데이터 대조하기 (데이터 대사)
-- 목표: 두 테이블을 비교해 한쪽에만 있는 행과 값이 다른 행을 LEFT JOIN 과 UNION ALL 로 찾는다.

-- 개념 설명
--   데이터 대사: 같은 거래를 기록한 두 자료(예: 쇼핑몰 주문 vs 결제사 내역)가 일치하는지 맞춰 보는 작업이다.
--   불일치 유형: (1) 주문만 있음 (2) 결제만 있음 (3) 양쪽에 있지만 금액이 다름.
--   LEFT JOIN 은 왼쪽 기준이라 한 번으로는 '오른쪽에만 있는 행'을 볼 수 없다.
--   FULL OUTER JOIN 은 MySQL 에 없으므로, 'LEFT JOIN 결과 + 오른쪽에만 있는 행'을 UNION ALL 로 이어 붙인다.
--   여러 번 결제: 결제가 나뉘어 있으면 주문번호별로 먼저 SUM 한 뒤 비교해야 행이 불어나지 않는다.

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS payments;

CREATE TABLE orders (
    order_no INTEGER PRIMARY KEY,
    amount   INTEGER NOT NULL
);

CREATE TABLE payments (
    id       INTEGER PRIMARY KEY,
    order_no INTEGER NOT NULL,
    amount   INTEGER NOT NULL
);

INSERT INTO orders (order_no, amount) VALUES
    (101, 30000),
    (102, 15000),
    (103, 50000),
    (104, 22000),
    (105, 8000);

INSERT INTO payments (id, order_no, amount) VALUES
    (1, 101, 30000),
    (2, 102, 12000),               -- 금액 불일치
    (3, 103, 20000),               -- 나눠서 결제 (1차)
    (4, 103, 30000),               -- 나눠서 결제 (2차)
    (5, 105, 8000),
    (6, 105, 8000),                -- 중복 결제
    (7, 106, 17000);               -- 주문에 없는 결제

-- 1) 주문은 있는데 결제가 없는 건
SELECT o.order_no, o.amount
FROM orders o
LEFT JOIN payments p ON p.order_no = o.order_no
WHERE p.order_no IS NULL
ORDER BY o.order_no;

-- 2) 결제는 있는데 주문이 없는 건
SELECT p.order_no, p.amount
FROM payments p
LEFT JOIN orders o ON o.order_no = p.order_no
WHERE o.order_no IS NULL
ORDER BY p.order_no;

-- 3) 금액이 다른 건 (결제를 주문번호별로 합친 뒤 비교)
SELECT o.order_no,
       o.amount AS order_amount,
       p.paid   AS paid_amount,
       p.paid - o.amount AS diff
FROM orders o
JOIN (
    SELECT order_no, SUM(amount) AS paid
    FROM payments
    GROUP BY order_no
) p ON p.order_no = o.order_no
WHERE o.amount <> p.paid
ORDER BY o.order_no;

-- 4) 전체 대사표: FULL OUTER JOIN 을 LEFT JOIN + UNION ALL 로 대신하기
WITH paid AS (
    SELECT order_no, SUM(amount) AS paid
    FROM payments
    GROUP BY order_no
),
recon AS (
    SELECT o.order_no, o.amount AS order_amount, p.paid AS paid_amount
    FROM orders o
    LEFT JOIN paid p ON p.order_no = o.order_no
    UNION ALL
    SELECT p.order_no, NULL, p.paid
    FROM paid p
    LEFT JOIN orders o ON o.order_no = p.order_no
    WHERE o.order_no IS NULL
)
SELECT order_no,
       order_amount,
       paid_amount,
       CASE
           WHEN order_amount IS NULL THEN '결제만 있음'
           WHEN paid_amount IS NULL THEN '결제 누락'
           WHEN paid_amount > order_amount THEN '초과 결제'
           WHEN paid_amount < order_amount THEN '부족 결제'
           ELSE '일치'
       END AS status
FROM recon
ORDER BY order_no;

-- 5) 총액 확인: 총액 차이만 보면 서로 상쇄되어 문제가 가려질 수 있다
SELECT (SELECT SUM(amount) FROM orders)   AS order_total,
       (SELECT SUM(amount) FROM payments) AS payment_total,
       (SELECT SUM(amount) FROM payments)
     - (SELECT SUM(amount) FROM orders)   AS diff;

-- 6) 중복 결제 의심: 같은 주문번호에 같은 금액이 두 번 이상
SELECT order_no, amount, COUNT(*) AS cnt
FROM payments
GROUP BY order_no, amount
HAVING COUNT(*) > 1;

-- 연습 문제
--   1) 4번의 대사표를 이용해 상태(status)별 건수를 구해 보세요.
--   2) 결제를 합치지 않고 orders 와 payments 를 바로 JOIN 해 금액을 비교하면
--      103번 주문이 어떻게 보이는지 확인하고, 이유를 설명해 보세요.
