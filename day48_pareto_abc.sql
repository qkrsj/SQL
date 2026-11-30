-- Day 48: 파레토 분석 (ABC 등급)
-- 목표: 상품별 매출을 큰 순서로 누적해서 "상위 몇 %가 매출의 80%를 만드는지" 찾고 A/B/C 등급을 매긴다.

-- 개념 설명
--   파레토 법칙(80:20): 소수의 상품이 매출 대부분을 차지하는 경우가 많다.
--   풀이 순서: 1) 상품별 매출을 GROUP BY 로 구한다.
--             2) 매출 큰 순서로 SUM OVER (ORDER BY ...) 누적합을 구한다.
--             3) 누적합 / 전체 매출 = 누적 비중(%). 전체 매출은 SUM(...) OVER () 로 구한다.
--             4) 누적 비중 기준으로 CASE WHEN 으로 등급을 나눈다. (A: 80% 이하, B: 95% 이하, C: 나머지)
--   주의: 누적 비중이 "그 상품을 포함한" 값이므로, 등급 경계 상품은 앞 등급에 들어간다.
--   매출이 같은 상품이 있으면 누적 순서가 흔들리므로 ORDER BY 에 product_id 도 함께 적는다.

DROP TABLE IF EXISTS product_sales;

CREATE TABLE product_sales (
    product_id   INTEGER PRIMARY KEY,
    product_name TEXT    NOT NULL,
    sales_amount INTEGER NOT NULL
);

INSERT INTO product_sales (product_id, product_name, sales_amount) VALUES
    (1,  '노트북',     5000),
    (2,  '모니터',     2500),
    (3,  '키보드',     1000),
    (4,  '마우스',      600),
    (5,  '헤드셋',      400),
    (6,  '웹캠',        250),
    (7,  'USB 허브',    150),
    (8,  '마우스패드',  60),
    (9,  '케이블',      30),
    (10, '스티커',      10);

-- 1) 매출 순위와 전체 대비 비중(%)
SELECT product_name,
       sales_amount,
       RANK() OVER (ORDER BY sales_amount DESC) AS sales_rank,
       ROUND(100.0 * sales_amount / SUM(sales_amount) OVER (), 1) AS share_pct
FROM product_sales
ORDER BY sales_amount DESC;

-- 2) 누적 매출과 누적 비중(%)
SELECT product_name,
       sales_amount,
       SUM(sales_amount) OVER (ORDER BY sales_amount DESC, product_id) AS cum_sales,
       ROUND(100.0 * SUM(sales_amount) OVER (ORDER BY sales_amount DESC, product_id)
                   / SUM(sales_amount) OVER (), 1) AS cum_pct
FROM product_sales
ORDER BY sales_amount DESC, product_id;

-- 3) ABC 등급 매기기
WITH cum AS (
    SELECT product_name,
           sales_amount,
           100.0 * SUM(sales_amount) OVER (ORDER BY sales_amount DESC, product_id)
                 / SUM(sales_amount) OVER () AS cum_pct
    FROM product_sales
)
SELECT product_name,
       sales_amount,
       ROUND(cum_pct, 1) AS cum_pct,
       CASE WHEN cum_pct <= 80 THEN 'A'
            WHEN cum_pct <= 95 THEN 'B'
            ELSE 'C' END AS abc_grade
FROM cum
ORDER BY sales_amount DESC, product_name;

-- 4) 등급별 상품 수와 매출 비중
WITH cum AS (
    SELECT sales_amount,
           100.0 * SUM(sales_amount) OVER (ORDER BY sales_amount DESC, product_id)
                 / SUM(sales_amount) OVER () AS cum_pct
    FROM product_sales
),
graded AS (
    SELECT sales_amount,
           CASE WHEN cum_pct <= 80 THEN 'A'
                WHEN cum_pct <= 95 THEN 'B'
                ELSE 'C' END AS abc_grade
    FROM cum
)
SELECT abc_grade,
       COUNT(*)                                               AS product_cnt,
       SUM(sales_amount)                                      AS grade_sales,
       ROUND(100.0 * SUM(sales_amount) / (SELECT SUM(sales_amount) FROM product_sales), 1) AS sales_share_pct
FROM graded
GROUP BY abc_grade
ORDER BY abc_grade;

-- 연습 문제
-- 1) 등급 기준을 A 70% 이하, B 90% 이하, 나머지 C 로 바꿔서 등급별 상품 수를 다시 구해 보세요.
-- 2) 누적 비중이 처음으로 80%를 넘는 상품(경계 상품)의 이름을 찾아 보세요.
