-- Day 55: 데이터 품질 검사 (NULL 비율, 중복, 고아 행, 값 범위)
-- 목표: 분석 전에 데이터가 믿을 만한지 SQL 로 점검하는 쿼리 패턴을 익힌다.

-- 개념 설명
--   NULL 비율: COUNT(*) 는 모든 행, COUNT(열) 은 NULL 이 아닌 행만 센다. 둘의 차이가 NULL 개수다.
--   중복 검사: GROUP BY 한 뒤 HAVING COUNT(*) > 1 로 같은 값이 여러 번 나온 키를 찾는다.
--   고아 행: 부모 테이블에 없는 외래키를 가진 행이다. LEFT JOIN 후 부모 쪽이 NULL 인 행을 찾거나 NOT EXISTS 를 쓴다.
--   값 범위 검사: 음수 금액, 미래 날짜, 허용되지 않는 상태값처럼 있을 수 없는 값을 WHERE 로 찾는다.
--   검사 쿼리는 '문제가 있는 행'을 돌려주도록 만들면, 결과가 0행일 때 통과라고 읽을 수 있다.

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    id    INTEGER PRIMARY KEY,
    name  VARCHAR(20) NOT NULL,
    email VARCHAR(50)
);

CREATE TABLE orders (
    id          INTEGER PRIMARY KEY,
    customer_id INTEGER,
    amount      INTEGER,
    status      VARCHAR(10),
    ordered_on  DATE
);

INSERT INTO customers (id, name, email) VALUES
    (1, '김하나', 'hana@example.com'),
    (2, '이두리', NULL),
    (3, '박세영', 'hana@example.com'),
    (4, '최넷',   'net@example.com');

INSERT INTO orders (id, customer_id, amount, status, ordered_on) VALUES
    (1, 1, 12000, 'paid',      '2026-11-01'),
    (2, 1, 8000,  'paid',      '2026-11-03'),
    (3, 2, NULL,  'paid',      '2026-11-05'),
    (4, 9, 15000, 'paid',      '2026-11-07'),
    (5, 3, -3000, 'refund',    '2026-11-08'),
    (6, 4, 20000, 'shipped',   '2026-11-09'),
    (7, 4, 20000, 'paid',      '2027-01-15'),
    (8, NULL, 5000, 'paid',    '2026-11-12');

-- 1) 열별 NULL 개수와 비율
SELECT COUNT(*)                              AS total_rows,
       COUNT(*) - COUNT(amount)              AS null_amount,
       COUNT(*) - COUNT(customer_id)         AS null_customer,
       ROUND(100.0 * (COUNT(*) - COUNT(amount)) / COUNT(*), 1) AS null_amount_pct
FROM orders;

-- 2) 중복 이메일 찾기 (같은 이메일을 쓰는 고객이 2명 이상)
SELECT email, COUNT(*) AS cnt
FROM customers
WHERE email IS NOT NULL
GROUP BY email
HAVING COUNT(*) > 1;

-- 3) 고아 행: 존재하지 않는 고객을 가리키는 주문 (customer_id 가 NULL 인 행은 제외)
SELECT o.id, o.customer_id
FROM orders o
LEFT JOIN customers c ON c.id = o.customer_id
WHERE o.customer_id IS NOT NULL
  AND c.id IS NULL;

-- 4) 값 범위 검사: 환불이 아닌데 금액이 0 이하이거나, 허용되지 않은 상태값
SELECT id, amount, status
FROM orders
WHERE (status <> 'refund' AND amount <= 0)
   OR status NOT IN ('paid', 'shipped', 'refund');

-- 5) 날짜 검사: 기준일(2026-12-07) 이후의 미래 주문
SELECT id, ordered_on
FROM orders
WHERE ordered_on > '2026-12-07';

-- 6) 검사 결과를 한 표로 모으기 (문제 건수가 0이면 통과)
SELECT 'amount NULL' AS check_name, COUNT(*) AS problems
FROM orders WHERE amount IS NULL
UNION ALL
SELECT 'customer_id NULL', COUNT(*)
FROM orders WHERE customer_id IS NULL
UNION ALL
SELECT 'orphan order', COUNT(*)
FROM orders o
WHERE o.customer_id IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM customers c WHERE c.id = o.customer_id)
UNION ALL
SELECT 'future date', COUNT(*)
FROM orders WHERE ordered_on > '2026-12-07';

-- 연습 문제
--   1) 고객 중 이메일이 NULL 이거나 다른 고객과 중복되는 고객의 id 와 이름을 모두 구해 보세요.
--   2) 주문이 한 건도 없는 고객 수와, 고객 정보가 없는 주문 수를 한 번에 보여 주는 쿼리를 작성해 보세요.
