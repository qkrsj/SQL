-- Day 64: 임시 테이블 (TEMPORARY TABLE)
-- 목표: 중간 결과를 임시 테이블에 담아 두고, 여러 번 다시 쓰며 단계별로 분석한다.

-- 개념 설명
--   임시 테이블은 지금 접속(세션)에서만 쓰는 테이블이다.
--     CREATE TEMPORARY TABLE 이름 AS SELECT ... ;
--   접속을 끊으면 자동으로 사라지고, 다른 접속에서는 보이지 않는다.
--   CTE(Day 19)는 문장 하나에서만 쓸 수 있지만, 임시 테이블은 이후 여러 문장에서 다시 쓸 수 있다.
--   뷰(Day 16)와 달리 만든 시점의 데이터를 복사해 저장하므로,
--   원본이 바뀌어도 임시 테이블의 값은 그대로다. (다시 만들어야 반영된다)
-- 주의: MySQL 은 한 쿼리 안에서 같은 임시 테이블을 두 번 참조할 수 없다. (셀프 조인 등은 오류)

DROP TABLE IF EXISTS customer_totals;
DROP TABLE IF EXISTS sales;

CREATE TABLE sales (
    sale_id   INTEGER PRIMARY KEY,
    customer  VARCHAR(20) NOT NULL,
    amount    INTEGER NOT NULL,
    sale_date DATE NOT NULL
);

INSERT INTO sales (sale_id, customer, amount, sale_date) VALUES
    (1, '김민수', 30000, '2026-11-02'),
    (2, '이서연', 120000, '2026-11-05'),
    (3, '김민수', 45000, '2026-11-12'),
    (4, '박지훈', 15000, '2026-11-18'),
    (5, '이서연', 80000, '2026-12-01'),
    (6, '최유진', 60000, '2026-12-03'),
    (7, '박지훈', 20000, '2026-12-08');

-- 1) 고객별 합계를 임시 테이블로 만든다
CREATE TEMPORARY TABLE customer_totals AS
SELECT customer, COUNT(*) AS order_count, SUM(amount) AS total_amount
FROM sales
GROUP BY customer;

SELECT customer, order_count, total_amount
FROM customer_totals
ORDER BY total_amount DESC;

-- 2) 같은 중간 결과를 다시 사용한다 (GROUP BY 를 또 쓰지 않아도 된다)
SELECT AVG(total_amount) AS avg_total, MAX(total_amount) AS max_total
FROM customer_totals;

-- 3) 열을 추가해 단계별로 가공한다. 원본 sales 는 바뀌지 않는다
ALTER TABLE customer_totals ADD COLUMN grade VARCHAR(10);

UPDATE customer_totals
SET grade = CASE WHEN total_amount >= 100000 THEN 'VIP'
                 WHEN total_amount >= 50000 THEN '우수'
                 ELSE '일반'
            END;

SELECT customer, total_amount, grade
FROM customer_totals
ORDER BY total_amount DESC;

-- 4) 일반 테이블과 조인한다
SELECT s.sale_date, s.customer, s.amount, t.grade
FROM sales s
INNER JOIN customer_totals t ON t.customer = s.customer
ORDER BY s.sale_date;

-- 5) 원본이 바뀌어도 임시 테이블은 만든 시점의 값을 유지한다
INSERT INTO sales (sale_id, customer, amount, sale_date)
VALUES (8, '박지훈', 100000, '2026-12-10');

SELECT t.customer, t.total_amount AS saved_total, SUM(s.amount) AS current_total
FROM customer_totals t
INNER JOIN sales s ON s.customer = t.customer
GROUP BY t.customer, t.total_amount
ORDER BY t.customer;

-- 6) 다 썼으면 삭제한다 (접속을 끊어도 사라진다)
DROP TABLE IF EXISTS customer_totals;

-- 연습 문제
--   1) 2026년 12월 판매만 담은 임시 테이블 december_sales 를 만들고, 건수와 합계를 구해 보세요.
--   2) 고객별 마지막 구매일을 임시 테이블로 만든 뒤, sales 와 조인해 각 고객의 마지막 구매 금액을 조회해 보세요.
