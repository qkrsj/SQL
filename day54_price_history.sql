-- Day 54: 변경 이력과 특정 시점 조회 (가격 이력)
-- 목표: 값이 바뀔 때마다 행을 쌓는 이력 테이블에서 현재 값, 특정 날짜의 값, 적용 기간을 구한다.

-- 개념 설명
--   이력 테이블: 가격을 UPDATE 로 덮어쓰지 않고, 바뀔 때마다 (상품, 적용 시작일, 가격) 한 행을 추가한다.
--   특정 시점의 값: 그 날짜 이전(당일 포함)의 적용 시작일 중 가장 늦은 행이 그날의 가격이다.
--   적용 종료일: LEAD 로 같은 상품의 '다음 시작일'을 가져온다. 다음 행이 없으면 NULL 이고, 지금도 적용 중이라는 뜻이다.
--   기간 조건: 'valid_from <= 날짜 AND 날짜 < valid_to' 처럼 시작은 포함, 종료는 제외한다.
--             그래야 바뀌는 날에 가격이 두 개로 잡히지 않는다.
--   윈도우 함수(LEAD, LAG)는 SQLite 3.25 이상, MySQL 8.0 이상에서 사용할 수 있다.

DROP TABLE IF EXISTS price_history;
DROP TABLE IF EXISTS sales;

CREATE TABLE price_history (
    product    VARCHAR(20) NOT NULL,
    valid_from DATE        NOT NULL,
    price      INTEGER     NOT NULL,
    PRIMARY KEY (product, valid_from)
);

CREATE TABLE sales (
    id       INTEGER PRIMARY KEY,
    product  VARCHAR(20) NOT NULL,
    sold_on  DATE        NOT NULL,
    quantity INTEGER     NOT NULL
);

INSERT INTO price_history (product, valid_from, price) VALUES
    ('키보드', '2026-01-01', 30000),
    ('키보드', '2026-03-01', 35000),
    ('키보드', '2026-05-01', 32000),
    ('마우스', '2026-01-01', 15000),
    ('마우스', '2026-04-15', 18000),
    ('모니터', '2026-02-01', 200000);

INSERT INTO sales (id, product, sold_on, quantity) VALUES
    (1, '키보드', '2026-02-10', 2),
    (2, '키보드', '2026-03-01', 1),
    (3, '키보드', '2026-05-20', 3),
    (4, '마우스', '2026-04-14', 4),
    (5, '마우스', '2026-04-15', 2),
    (6, '모니터', '2026-03-05', 1);

-- 1) 상품별 현재(가장 최근) 가격: 상관 서브쿼리로 마지막 시작일 찾기
SELECT h.product, h.valid_from, h.price
FROM price_history h
WHERE h.valid_from = (
    SELECT MAX(x.valid_from)
    FROM price_history x
    WHERE x.product = h.product
)
ORDER BY h.product;

-- 2) 2026-04-01 시점의 가격: 그 날짜까지의 이력 중 마지막 행
SELECT h.product, h.price
FROM price_history h
WHERE h.valid_from = (
    SELECT MAX(x.valid_from)
    FROM price_history x
    WHERE x.product = h.product
      AND x.valid_from <= '2026-04-01'
)
ORDER BY h.product;

-- 3) 가격별 적용 기간 만들기 (valid_to 가 NULL 이면 현재 적용 중)
SELECT product, price, valid_from,
       LEAD(valid_from) OVER (PARTITION BY product ORDER BY valid_from) AS valid_to
FROM price_history
ORDER BY product, valid_from;

-- 4) 판매 시점의 가격으로 매출 계산하기
WITH periods AS (
    SELECT product, price, valid_from,
           LEAD(valid_from) OVER (PARTITION BY product ORDER BY valid_from) AS valid_to
    FROM price_history
)
SELECT s.id, s.product, s.sold_on, s.quantity, p.price,
       s.quantity * p.price AS amount
FROM sales s
JOIN periods p
  ON  p.product = s.product
  AND p.valid_from <= s.sold_on
  AND (p.valid_to IS NULL OR s.sold_on < p.valid_to)
ORDER BY s.id;

-- 5) 직전 가격과 비교한 변동액
SELECT product, valid_from, price,
       price - LAG(price) OVER (PARTITION BY product ORDER BY valid_from) AS diff
FROM price_history
ORDER BY product, valid_from;

-- 연습 문제
-- 문제 1) 가격이 한 번이라도 내려간 적이 있는 상품의 이름, 내려간 날짜, 변동액을 구해 보세요.
--        (힌트: 5번 쿼리를 CTE 로 감싸고 WHERE diff < 0 조건을 씁니다)
-- 문제 2) 4번 쿼리를 이용해 상품별 총 매출액을 구해 보세요.
--        (힌트: GROUP BY s.product 와 SUM(s.quantity * p.price) 를 씁니다)
