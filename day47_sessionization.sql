-- Day 47: 세션 나누기 (Sessionization)
-- 목표: 사용자의 클릭 로그를 "30분 이상 쉬면 새 세션" 규칙으로 세션 단위로 묶고, 세션별 지표를 구한다.

-- 개념 설명
--   로그에는 세션 번호가 없고 클릭 시각만 있는 경우가 많다. 이때 직접 세션을 정의해야 한다.
--   규칙 예시: 같은 사용자의 바로 이전 클릭과 30분(1800초) 넘게 차이 나면 새 세션이 시작된다.
--   풀이 순서: 1) LAG 로 이전 클릭 시각을 가져온다.
--             2) 이전 시각이 없거나 간격이 30분 초과면 새 세션 표시(is_new = 1), 아니면 0.
--             3) is_new 를 누적합(SUM OVER)하면 사용자별 세션 번호가 된다.
--             4) 세션 번호로 GROUP BY 해서 시작·종료 시각, 클릭 수, 체류 시간을 구한다.
--   시각 차이(초)는 SQLite 에서 STRFTIME('%s', 시각) 끼리 빼서 계산한다.
--   (MySQL 에서는 TIMESTAMPDIFF(SECOND, 이전, 현재) 를 사용한다.)

DROP TABLE IF EXISTS click_logs;

CREATE TABLE click_logs (
    log_id     INTEGER PRIMARY KEY,
    user_id    INTEGER  NOT NULL,
    clicked_at DATETIME NOT NULL
);

INSERT INTO click_logs (log_id, user_id, clicked_at) VALUES
    (1,  1, '2026-11-01 09:00:00'),
    (2,  1, '2026-11-01 09:10:00'),
    (3,  1, '2026-11-01 09:35:00'),
    (4,  1, '2026-11-01 14:00:00'),
    (5,  1, '2026-11-01 14:20:00'),
    (6,  2, '2026-11-01 10:00:00'),
    (7,  2, '2026-11-01 10:50:00'),
    (8,  2, '2026-11-01 10:55:00'),
    (9,  2, '2026-11-02 08:00:00'),
    (10, 3, '2026-11-01 23:50:00'),
    (11, 3, '2026-11-02 00:10:00');

-- 1) 이전 클릭 시각과 간격(초) 확인: 사용자별 첫 클릭은 이전 시각이 NULL
SELECT user_id,
       clicked_at,
       LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at) AS prev_clicked_at,
       STRFTIME('%s', clicked_at)
         - STRFTIME('%s', LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at)) AS gap_sec
FROM click_logs
ORDER BY user_id, clicked_at;

-- 2) 새 세션 시작 표시(is_new): 첫 클릭이거나 간격이 1800초 초과면 1
WITH gaps AS (
    SELECT user_id,
           clicked_at,
           STRFTIME('%s', clicked_at)
             - STRFTIME('%s', LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at)) AS gap_sec
    FROM click_logs
)
SELECT user_id,
       clicked_at,
       gap_sec,
       CASE WHEN gap_sec IS NULL OR gap_sec > 1800 THEN 1 ELSE 0 END AS is_new
FROM gaps
ORDER BY user_id, clicked_at;

-- 3) 누적합으로 세션 번호 붙이기
WITH gaps AS (
    SELECT user_id,
           clicked_at,
           STRFTIME('%s', clicked_at)
             - STRFTIME('%s', LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at)) AS gap_sec
    FROM click_logs
),
flagged AS (
    SELECT user_id,
           clicked_at,
           CASE WHEN gap_sec IS NULL OR gap_sec > 1800 THEN 1 ELSE 0 END AS is_new
    FROM gaps
)
SELECT user_id,
       clicked_at,
       SUM(is_new) OVER (PARTITION BY user_id ORDER BY clicked_at) AS session_no
FROM flagged
ORDER BY user_id, clicked_at;

-- 4) 세션별 요약: 시작·종료 시각, 클릭 수, 체류 시간(분)
WITH gaps AS (
    SELECT user_id,
           clicked_at,
           STRFTIME('%s', clicked_at)
             - STRFTIME('%s', LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at)) AS gap_sec
    FROM click_logs
),
flagged AS (
    SELECT user_id,
           clicked_at,
           CASE WHEN gap_sec IS NULL OR gap_sec > 1800 THEN 1 ELSE 0 END AS is_new
    FROM gaps
),
sessions AS (
    SELECT user_id,
           clicked_at,
           SUM(is_new) OVER (PARTITION BY user_id ORDER BY clicked_at) AS session_no
    FROM flagged
)
SELECT user_id,
       session_no,
       MIN(clicked_at) AS session_start,
       MAX(clicked_at) AS session_end,
       COUNT(*)        AS click_cnt,
       (STRFTIME('%s', MAX(clicked_at)) - STRFTIME('%s', MIN(clicked_at))) / 60 AS duration_min
FROM sessions
GROUP BY user_id, session_no
ORDER BY user_id, session_no;

-- 5) 사용자별 세션 수와 세션당 평균 클릭 수
WITH gaps AS (
    SELECT user_id,
           clicked_at,
           STRFTIME('%s', clicked_at)
             - STRFTIME('%s', LAG(clicked_at) OVER (PARTITION BY user_id ORDER BY clicked_at)) AS gap_sec
    FROM click_logs
),
flagged AS (
    SELECT user_id,
           CASE WHEN gap_sec IS NULL OR gap_sec > 1800 THEN 1 ELSE 0 END AS is_new
    FROM gaps
)
SELECT user_id,
       SUM(is_new)                           AS session_cnt,
       COUNT(*)                              AS click_cnt,
       ROUND(1.0 * COUNT(*) / SUM(is_new), 1) AS avg_clicks_per_session
FROM flagged
GROUP BY user_id
ORDER BY user_id;

-- 연습 문제
-- 1) 세션 기준을 30분에서 60분으로 바꾸면 사용자별 세션 수가 어떻게 달라지는지 확인해 보세요.
-- 2) 클릭이 1번뿐인 세션(이탈 세션)의 개수와 전체 세션 대비 비율(%)을 구해 보세요.
