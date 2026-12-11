-- Day 59: 소계와 총계가 있는 보고서 만들기 (ROLLUP 대체)
-- 목표: GROUP BY 결과에 지역별 소계와 전체 총계 행을 붙여, 한 표로 보고서 형태의 집계를 만든다.

-- 개념 설명
--   MySQL 에는 GROUP BY ... WITH ROLLUP 이 있지만 SQLite 에는 없다.
--   두 DB 에서 모두 동작하도록 UNION ALL 로 '상세 행 + 소계 행 + 총계 행'을 직접 이어 붙인다.
--   소계·총계 행에서 쓰지 않는 열은 '전체' 같은 라벨 문자열로 채워 열 개수와 타입을 맞춘다.
--   UNION ALL 결과는 정렬 순서가 보장되지 않으므로, 정렬용 열(level)을 만들어 ORDER BY 에 쓴다.
--   정렬용 열은 상세 = 0, 소계 = 1, 총계 = 2 로 정하고, 같은 지역 안에서 상세가 먼저, 소계가 뒤에 오게 한다.
--   서브쿼리로 총합을 구해 두면 각 행의 비중(%)도 같은 쿼리에서 계산할 수 있다.

DROP TABLE IF EXISTS region_sales;

CREATE TABLE region_sales (
    region   TEXT    NOT NULL,   -- 지역
    category TEXT    NOT NULL,   -- 카테고리
    revenue  INTEGER NOT NULL    -- 매출
);

INSERT INTO region_sales (region, category, revenue) VALUES
    ('서울', '노트북', 900),
    ('서울', '마우스', 120),
    ('서울', '키보드', 280),
    ('부산', '노트북', 500),
    ('부산', '마우스', 90),
    ('부산', '키보드', 160),
    ('대구', '노트북', 300),
    ('대구', '키보드', 110);

-- 1) 총계만 구하기: GROUP BY 없이 전체를 한 행으로 집계
SELECT '전체' AS region, SUM(revenue) AS total_revenue
FROM region_sales;

-- 2) 지역별 소계
SELECT region, SUM(revenue) AS subtotal
FROM region_sales
GROUP BY region
ORDER BY region;

-- 3) 상세 + 지역별 소계 + 전체 총계를 한 표로 (ROLLUP 흉내)
SELECT region, category, revenue
FROM (
    SELECT region, category, revenue, 0 AS level
    FROM region_sales
    UNION ALL
    SELECT region, '소계', SUM(revenue), 1
    FROM region_sales
    GROUP BY region
    UNION ALL
    SELECT '전체', '총계', SUM(revenue), 2
    FROM region_sales
) AS report
ORDER BY CASE WHEN level = 2 THEN 1 ELSE 0 END,   -- 총계는 맨 아래
         region, level, category;

-- 4) 각 지역이 전체 매출에서 차지하는 비중(%)
SELECT region,
       SUM(revenue) AS subtotal,
       ROUND(100.0 * SUM(revenue) / (SELECT SUM(revenue) FROM region_sales), 1) AS share_pct
FROM region_sales
GROUP BY region
ORDER BY subtotal DESC;

-- 5) 카테고리별 소계와 총계를 가로로 보기: 지역 × 카테고리 교차표에 합계 열·행 추가
SELECT region,
       SUM(CASE WHEN category = '노트북' THEN revenue ELSE 0 END) AS notebook,
       SUM(CASE WHEN category = '마우스' THEN revenue ELSE 0 END) AS mouse,
       SUM(CASE WHEN category = '키보드' THEN revenue ELSE 0 END) AS keyboard,
       SUM(revenue) AS row_total
FROM region_sales
GROUP BY region
UNION ALL
SELECT '합계',
       SUM(CASE WHEN category = '노트북' THEN revenue ELSE 0 END),
       SUM(CASE WHEN category = '마우스' THEN revenue ELSE 0 END),
       SUM(CASE WHEN category = '키보드' THEN revenue ELSE 0 END),
       SUM(revenue)
FROM region_sales;

-- 6) 소계 행만 따로 걸러내기: 위 3번 쿼리를 CTE 로 만들고 소계·총계만 조회
WITH report AS (
    SELECT region, category, revenue, 0 AS level FROM region_sales
    UNION ALL
    SELECT region, '소계', SUM(revenue), 1 FROM region_sales GROUP BY region
    UNION ALL
    SELECT '전체', '총계', SUM(revenue), 2 FROM region_sales
)
SELECT region, category, revenue
FROM report
WHERE level > 0
ORDER BY level, region;

-- 연습 문제
--   1) 3번 쿼리에 '카테고리별 소계'(지역 무관) 행도 추가해, 지역 소계와 카테고리 소계가 모두 보이게 해 보세요.
--   2) 5번 교차표의 각 셀을 해당 지역 합계로 나눠 비중(%)으로 바꿔 보세요.
