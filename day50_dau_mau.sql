-- Day 50: 활성 사용자 지표 (DAU, WAU, MAU, 고착도)
-- 목표: 날짜별·주별·월별로 서비스를 실제로 쓴 사용자 수를 세고, 서비스가 얼마나 습관처럼 쓰이는지 비교한다.

-- 개념 설명
--   DAU: 하루 동안 활동한 순 사용자 수   (Daily Active Users)
--   WAU: 한 주 동안 활동한 순 사용자 수  (Weekly Active Users)
--   MAU: 한 달 동안 활동한 순 사용자 수  (Monthly Active Users)
--   핵심은 COUNT(*) 가 아니라 COUNT(DISTINCT user_id) 다. 한 사용자가 하루에 10번 접속해도 1명이다.
--   고착도(Stickiness) = DAU / MAU. 한 달 사용자 중 매일 얼마나 들어오는지를 보여 준다. 높을수록 습관적으로 쓴다.
--   날짜 자르기: SUBSTR(활동일, 1, 7) 은 '2026-11' 처럼 월을 만든다. (SQLite·MySQL 공통)
--   주 단위 묶기: 이 파일에서는 단순하게 '1일~7일 = 1주차' 처럼 일자로 나눈다.
--     (일자 - 1) / 7 + 1 에서 정수 나눗셈을 쓰므로 SQLite·MySQL 모두 같게 동작하도록 CAST 를 사용한다.

DROP TABLE IF EXISTS activity;

CREATE TABLE activity (
    log_id   INTEGER PRIMARY KEY,
    user_id  INTEGER NOT NULL,
    act_date TEXT    NOT NULL   -- 'YYYY-MM-DD'
);

INSERT INTO activity (log_id, user_id, act_date) VALUES
    (1,  1, '2026-11-01'), (2,  2, '2026-11-01'), (3,  1, '2026-11-01'),  -- 1번 사용자는 하루에 2번 기록
    (4,  1, '2026-11-02'), (5,  3, '2026-11-02'),
    (6,  1, '2026-11-03'), (7,  2, '2026-11-03'), (8,  3, '2026-11-03'), (9, 4, '2026-11-03'),
    (10, 1, '2026-11-08'), (11, 2, '2026-11-08'),
    (12, 3, '2026-11-09'),
    (13, 1, '2026-11-10'), (14, 4, '2026-11-10'), (15, 5, '2026-11-10'),
    (16, 2, '2026-11-15'), (17, 5, '2026-11-15'),
    (18, 1, '2026-11-16'), (19, 2, '2026-11-16'), (20, 5, '2026-11-16'),
    (21, 3, '2026-11-22'),
    (22, 1, '2026-11-23'), (23, 6, '2026-11-23'),
    (24, 1, '2026-12-01'), (25, 2, '2026-12-01'),
    (26, 7, '2026-12-01'),
    (27, 1, '2026-12-02'), (28, 7, '2026-12-02');

-- 1) 로그 수와 DAU 의 차이: 같은 사용자의 중복 기록을 제거해야 한다
SELECT act_date,
       COUNT(*)                AS log_cnt,
       COUNT(DISTINCT user_id) AS dau
FROM activity
GROUP BY act_date
ORDER BY act_date;

-- 2) MAU: 월별 순 사용자 수
SELECT SUBSTR(act_date, 1, 7)  AS month,
       COUNT(DISTINCT user_id) AS mau
FROM activity
GROUP BY SUBSTR(act_date, 1, 7)
ORDER BY month;

-- 3) WAU: 월 안에서 '1~7일, 8~14일, ...' 로 묶은 주차별 순 사용자 수
SELECT SUBSTR(act_date, 1, 7) AS month,
       (CAST(SUBSTR(act_date, 9, 2) AS INTEGER) - 1) / 7 + 1 AS week_no,
       COUNT(DISTINCT user_id) AS wau
FROM activity
GROUP BY SUBSTR(act_date, 1, 7),
         (CAST(SUBSTR(act_date, 9, 2) AS INTEGER) - 1) / 7 + 1
ORDER BY month, week_no;

-- 4) 월별 평균 DAU 와 고착도(평균 DAU / MAU)
--    먼저 날짜별 DAU 를 CTE 로 만든 뒤, 월 단위로 평균을 낸다.
WITH daily AS (
    SELECT act_date,
           SUBSTR(act_date, 1, 7)  AS month,
           COUNT(DISTINCT user_id) AS dau
    FROM activity
    GROUP BY act_date
),
monthly AS (
    SELECT SUBSTR(act_date, 1, 7)  AS month,
           COUNT(DISTINCT user_id) AS mau
    FROM activity
    GROUP BY SUBSTR(act_date, 1, 7)
)
SELECT m.month,
       m.mau,
       ROUND(AVG(d.dau), 2)                    AS avg_dau,
       ROUND(100.0 * AVG(d.dau) / m.mau, 1)   AS stickiness_pct
FROM monthly m
JOIN daily d ON d.month = m.month
GROUP BY m.month, m.mau
ORDER BY m.month;

-- 5) 11월 사용자를 활동 일수로 나누기: 헤비 유저 vs 라이트 유저
SELECT user_id,
       COUNT(DISTINCT act_date) AS active_days,
       CASE WHEN COUNT(DISTINCT act_date) >= 5 THEN '헤비'
            WHEN COUNT(DISTINCT act_date) >= 2 THEN '보통'
            ELSE '라이트' END   AS segment
FROM activity
WHERE act_date LIKE '2026-11-%'
GROUP BY user_id
ORDER BY active_days DESC, user_id;

-- 연습 문제
-- 문제 1) 11월에만 활동했고 12월에는 활동이 없는 사용자(이탈 후보)의 user_id 를 구해 보세요.
--        (힌트: NOT EXISTS 또는 NOT IN 사용)
-- 문제 2) 12월의 신규 활동 사용자(11월에는 없고 12월에 처음 등장한 사용자) 수를 구해 보세요.
