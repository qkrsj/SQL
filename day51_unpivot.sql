-- Day 51: 열을 행으로 바꾸기 (UNPIVOT, UNION ALL)
-- 목표: 가로로 넓게 저장된 표(월별 컬럼 등)를 세로로 긴 표로 바꿔서 집계·정렬·비교하기 쉽게 만든다.

-- 개념 설명
--   넓은 표(wide): jan_sales, feb_sales, mar_sales 처럼 값이 컬럼으로 나뉘어 있는 형태. 사람이 보기엔 편하다.
--   긴 표(long):   (상품, 월, 매출) 처럼 한 행에 값 하나만 있는 형태. GROUP BY, ORDER BY, 윈도우 함수에 알맞다.
--   UNPIVOT: 넓은 표를 긴 표로 바꾸는 작업. SQLite·MySQL 에는 UNPIVOT 키워드가 없으므로
--            컬럼마다 SELECT 를 하나씩 쓰고 UNION ALL 로 이어 붙이는 방식을 쓴다.
--   UNION ALL: 중복을 지우지 않고 그대로 이어 붙인다. (UNION 은 중복을 제거하므로 값이 같은 행이 사라질 수 있다.)
--   각 SELECT 에 '월' 이름을 상수 문자열로 넣어 주면, 어느 컬럼에서 왔는지 구분할 수 있다.
--   반대 작업(긴 표 -> 넓은 표)은 Day 23 의 조건부 집계(CASE WHEN + SUM)로 한다.

DROP TABLE IF EXISTS monthly_wide;

CREATE TABLE monthly_wide (
    product   TEXT PRIMARY KEY,
    jan_sales INTEGER,
    feb_sales INTEGER,
    mar_sales INTEGER
);

INSERT INTO monthly_wide (product, jan_sales, feb_sales, mar_sales) VALUES
    ('노트북', 500, 450, 620),
    ('마우스', 120, 130, 110),
    ('키보드', 200, NULL, 240),   -- 2월은 판매 기록이 없음(NULL)
    ('모니터', 300, 300, 280);

-- 1) 넓은 표 그대로 보기
SELECT * FROM monthly_wide;

-- 2) UNPIVOT: 월별 컬럼 3개를 (product, month, sales) 행으로 펼치기
SELECT product, '1월' AS month, jan_sales AS sales FROM monthly_wide
UNION ALL
SELECT product, '2월', feb_sales FROM monthly_wide
UNION ALL
SELECT product, '3월', mar_sales FROM monthly_wide
ORDER BY product, month;

-- 3) 긴 표로 바꾸면 집계가 쉬워진다: 월별 전체 매출 합계 (NULL 은 SUM 이 알아서 무시)
WITH monthly_long AS (
    SELECT product, '1월' AS month, jan_sales AS sales FROM monthly_wide
    UNION ALL
    SELECT product, '2월', feb_sales FROM monthly_wide
    UNION ALL
    SELECT product, '3월', mar_sales FROM monthly_wide
)
SELECT month,
       SUM(sales) AS total_sales,
       COUNT(sales) AS recorded_cnt   -- NULL 이 아닌 기록 수
FROM monthly_long
GROUP BY month
ORDER BY month;

-- 4) 상품별로 가장 매출이 큰 달 찾기 (NULL 행은 제외하고 ROW_NUMBER 로 1등만 선택)
WITH monthly_long AS (
    SELECT product, '1월' AS month, jan_sales AS sales FROM monthly_wide
    UNION ALL
    SELECT product, '2월', feb_sales FROM monthly_wide
    UNION ALL
    SELECT product, '3월', mar_sales FROM monthly_wide
),
ranked AS (
    SELECT product, month, sales,
           ROW_NUMBER() OVER (PARTITION BY product ORDER BY sales DESC, month) AS rn
    FROM monthly_long
    WHERE sales IS NOT NULL
)
SELECT product, month AS best_month, sales
FROM ranked
WHERE rn = 1
ORDER BY product;

-- 5) NULL 을 0 으로 채워 모든 (상품, 월) 조합을 빠짐없이 보여 주기
SELECT product, '1월' AS month, COALESCE(jan_sales, 0) AS sales FROM monthly_wide
UNION ALL
SELECT product, '2월', COALESCE(feb_sales, 0) FROM monthly_wide
UNION ALL
SELECT product, '3월', COALESCE(mar_sales, 0) FROM monthly_wide
ORDER BY product, month;

-- 연습 문제
-- 문제 1) 긴 표로 바꾼 뒤, 상품별 3개월 평균 매출을 구해 보세요. (NULL 인 달은 평균 계산에서 제외됩니다)
-- 문제 2) 4월 컬럼(apr_sales)이 새로 생겼다고 가정하고, 2번 쿼리에 어떤 줄을 추가하면 되는지 써 보세요.
--        (힌트: UNPIVOT 은 컬럼이 늘 때마다 SELECT 한 줄을 직접 추가해야 합니다)
