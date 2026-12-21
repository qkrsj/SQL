-- Day 69: 상위 몇 %인지 구하기 (PERCENT_RANK, CUME_DIST)
-- 목표: 순위가 아니라 "상위 몇 %" 같은 상대적 위치를 윈도우 함수로 계산하고, 상위 10% 추출과 등급 나누기에 활용한다.

-- 개념 설명
--   RANK()        : 몇 등인지 (1, 2, 3 ...)
--   PERCENT_RANK(): (RANK - 1) / (전체 행 수 - 1)  → 0 ~ 1. 1등은 항상 0, 꼴등은 1. "나보다 위에 있는 비율"
--   CUME_DIST()   : (나 이하인 행 수) / (전체 행 수) → 0 초과 ~ 1. "나까지 포함한 누적 비율"
--   점수가 높은 사람이 위로 가게 하려면 OVER (ORDER BY score DESC) 로 정렬한다.
--   동점은 같은 값을 받는다. (RANK 와 같은 방식)
--   PARTITION BY 를 쓰면 그룹(반)별로 따로 계산한다.
--   주의: 백분율로 보려면 100 을 곱하고 ROUND 로 자른다. 정수 나눗셈 함정은 윈도우 함수에서는 없다. (결과가 실수)
--   MySQL 8.0 과 SQLite 3.25 이상에서 동일하게 동작한다.

DROP TABLE IF EXISTS exam;

CREATE TABLE exam (
    id    INTEGER PRIMARY KEY,
    name  VARCHAR(20) NOT NULL,
    class VARCHAR(5)  NOT NULL,
    score INTEGER     NOT NULL
);

INSERT INTO exam (id, name, class, score) VALUES
    (1,  '가온', 'A', 95),
    (2,  '나래', 'A', 88),
    (3,  '다솜', 'A', 88),
    (4,  '라온', 'A', 72),
    (5,  '마루', 'A', 60),
    (6,  '바다', 'B', 98),
    (7,  '사랑', 'B', 85),
    (8,  '아름', 'B', 79),
    (9,  '자람', 'B', 65),
    (10, '차오', 'B', 50);

-- 1) 순위, PERCENT_RANK, CUME_DIST 한 번에 비교 (전체 10명)
SELECT
    name,
    score,
    RANK()         OVER (ORDER BY score DESC)                    AS rnk,
    ROUND(PERCENT_RANK() OVER (ORDER BY score DESC), 3)          AS pct_rank,
    ROUND(CUME_DIST()    OVER (ORDER BY score DESC), 3)          AS cume_dist
FROM exam
ORDER BY score DESC, id;
-- 결과: 바다 98 → rnk 1, pct_rank 0.0, cume_dist 0.1
--       나래·다솜 88 은 동점이라 rnk 3, pct_rank 0.222, cume_dist 0.4 로 같은 값을 받는다.
--       (CUME_DIST 는 동점자를 모두 포함해 센다: 98, 95, 88, 88 → 4명 / 10명 = 0.4)

-- 2) "상위 몇 %" 로 읽기 쉽게 표시 (CUME_DIST 가 직관적이다)
SELECT
    name,
    score,
    ROUND(CUME_DIST() OVER (ORDER BY score DESC) * 100, 1) AS top_percent
FROM exam
ORDER BY score DESC, id;
-- 결과: 바다 → 상위 10.0%, 가온 → 상위 20.0%, 나래·다솜 → 상위 40.0%, 차오 → 상위 100.0%

-- 3) 상위 30% 이내 학생만 뽑기 (윈도우 함수 결과는 WHERE 에 바로 못 쓰므로 서브쿼리로 감싼다)
SELECT name, score, top_percent
FROM (
    SELECT
        name,
        score,
        CUME_DIST() OVER (ORDER BY score DESC) AS top_percent
    FROM exam
) AS t
WHERE top_percent <= 0.3
ORDER BY score DESC;
-- 결과: 바다(0.1), 가온(0.2) 두 명. 동점인 나래·다솜은 CUME_DIST 가 0.4 라서 제외된다.

-- 4) 반별로 따로 계산: PARTITION BY
SELECT
    class,
    name,
    score,
    ROUND(CUME_DIST() OVER (PARTITION BY class ORDER BY score DESC) * 100, 1) AS class_top_percent
FROM exam
ORDER BY class, score DESC, id;
-- 결과: A반 가온 20.0, 나래·다솜 60.0, 라온 80.0, 마루 100.0   (동점 둘을 모두 세므로 40 이 아니라 60)
--       B반 바다 20.0, 사랑 40.0, 아름 60.0, 자람 80.0, 차오 100.0

-- 5) 상위 비율에 따라 등급 매기기 (CASE WHEN 과 함께)
SELECT
    name,
    score,
    CASE
        WHEN top_percent <= 0.2 THEN 'S'
        WHEN top_percent <= 0.5 THEN 'A'
        WHEN top_percent <= 0.8 THEN 'B'
        ELSE 'C'
    END AS grade
FROM (
    SELECT name, score, CUME_DIST() OVER (ORDER BY score DESC) AS top_percent
    FROM exam
) AS t
ORDER BY score DESC, name;
-- 결과: 바다·가온 S / 나래·다솜·사랑 A / 아름·라온·자람 B / 마루·차오 C

-- 6) 등급별 인원 수
SELECT grade, COUNT(*) AS cnt
FROM (
    SELECT
        CASE
            WHEN CUME_DIST() OVER (ORDER BY score DESC) <= 0.2 THEN 'S'
            WHEN CUME_DIST() OVER (ORDER BY score DESC) <= 0.5 THEN 'A'
            WHEN CUME_DIST() OVER (ORDER BY score DESC) <= 0.8 THEN 'B'
            ELSE 'C'
        END AS grade
    FROM exam
) AS t
GROUP BY grade
ORDER BY grade;
-- 결과: A 3, B 3, C 2, S 2

-- 연습 문제
-- 1) 전체 학생 중 PERCENT_RANK 가 0.5 이하(상위 절반)인 학생의 이름과 점수를 구해 보세요.
-- 2) 반별로 CUME_DIST 기준 상위 40% 이내 학생만 구해 보세요. (PARTITION BY class)
