-- Day 58: 전월 대비 순위 변동 구하기
-- 목표: 월별로 순위를 매기고, 같은 상품의 지난달 순위와 비교해 순위가 오른 상품·떨어진 상품을 찾는다.

-- 개념 설명
--   RANK() OVER (PARTITION BY 월 ORDER BY 매출 DESC): 월마다 따로 순위를 매긴다.
--   LAG(순위) OVER (PARTITION BY 상품 ORDER BY 월): 같은 상품의 직전 달 순위를 가져온다.
--   순위 변동 = 지난달 순위 - 이번 달 순위 (양수면 상승, 음수면 하락, 0이면 유지).
--   지난달 순위가 NULL 이면 처음 등장한 상품(신규 진입)이다.
--   윈도우 함수는 같은 SELECT 안에서 겹쳐 쓸 수 없으므로, 순위를 CTE 로 먼저 만든 뒤 LAG 를 적용한다.
--   월은 'YYYY-MM' 문자열이라 정렬하면 시간 순서와 같다.

DROP TABLE IF EXISTS monthly_sales;

CREATE TABLE monthly_sales (
    month   TEXT    NOT NULL,   -- 'YYYY-MM'
    product TEXT    NOT NULL,
    revenue INTEGER NOT NULL,
    PRIMARY KEY (month, product)
);

INSERT INTO monthly_sales (month, product, revenue) VALUES
    ('2026-09', '노트북', 900),
    ('2026-09', '마우스', 300),
    ('2026-09', '키보드', 500),
    ('2026-09', '모니터', 700),
    ('2026-10', '노트북', 800),
    ('2026-10', '마우스', 450),
    ('2026-10', '키보드', 650),
    ('2026-10', '모니터', 650),
    ('2026-11', '노트북', 700),
    ('2026-11', '마우스', 900),
    ('2026-11', '키보드', 600),
    ('2026-11', '모니터', 400),
    ('2026-11', '웹캠',   500);

-- 1) 월별 매출 순위 (동점이면 같은 순위)
SELECT month, product, revenue,
       RANK() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
FROM monthly_sales
ORDER BY month, rnk, product;

-- 2) 지난달 순위 붙이기: 순위를 CTE 로 만든 뒤 LAG 적용
WITH ranked AS (
    SELECT month, product, revenue,
           RANK() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
    FROM monthly_sales
)
SELECT month, product, rnk,
       LAG(rnk) OVER (PARTITION BY product ORDER BY month) AS prev_rnk
FROM ranked
ORDER BY month, rnk, product;

-- 3) 순위 변동과 상태 표시 (신규 진입 포함)
WITH ranked AS (
    SELECT month, product, revenue,
           RANK() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
    FROM monthly_sales
),
with_prev AS (
    SELECT month, product, revenue, rnk,
           LAG(rnk) OVER (PARTITION BY product ORDER BY month) AS prev_rnk
    FROM ranked
)
SELECT month, product, rnk, prev_rnk,
       prev_rnk - rnk AS change,
       CASE
           WHEN prev_rnk IS NULL   THEN '신규'
           WHEN prev_rnk - rnk > 0 THEN '상승'
           WHEN prev_rnk - rnk < 0 THEN '하락'
           ELSE '유지'
       END AS status
FROM with_prev
ORDER BY month, rnk, product;

-- 4) 가장 최근 달에서 순위가 가장 많이 오른 상품
WITH ranked AS (
    SELECT month, product,
           RANK() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
    FROM monthly_sales
),
with_prev AS (
    SELECT month, product, rnk,
           LAG(rnk) OVER (PARTITION BY product ORDER BY month) AS prev_rnk
    FROM ranked
)
SELECT product, prev_rnk, rnk, prev_rnk - rnk AS change
FROM with_prev
WHERE month = (SELECT MAX(month) FROM monthly_sales)
  AND prev_rnk IS NOT NULL
ORDER BY change DESC
LIMIT 1;

-- 5) 순위 대신 매출 증감률로 비교: 순위가 같아도 매출 흐름은 다를 수 있다
SELECT month, product, revenue,
       LAG(revenue) OVER (PARTITION BY product ORDER BY month) AS prev_revenue,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (PARTITION BY product ORDER BY month))
             / LAG(revenue) OVER (PARTITION BY product ORDER BY month), 1) AS growth_pct
FROM monthly_sales
ORDER BY product, month;

-- 6) 월별 순위 상승·하락·신규 건수 요약
WITH ranked AS (
    SELECT month, product,
           RANK() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
    FROM monthly_sales
),
with_prev AS (
    SELECT month, product, rnk,
           LAG(rnk) OVER (PARTITION BY product ORDER BY month) AS prev_rnk
    FROM ranked
)
SELECT month,
       SUM(CASE WHEN prev_rnk - rnk > 0 THEN 1 ELSE 0 END) AS up_cnt,
       SUM(CASE WHEN prev_rnk - rnk < 0 THEN 1 ELSE 0 END) AS down_cnt,
       SUM(CASE WHEN prev_rnk IS NULL THEN 1 ELSE 0 END)   AS new_cnt
FROM with_prev
GROUP BY month
ORDER BY month;

-- 연습 문제
--   1) 3번 결과에서 '하락'한 상품만 골라 하락 폭이 큰 순서대로 보여 주세요.
--   2) 2026-10 에 1위였던 상품이 2026-11 에는 몇 위인지 구해 보세요.
