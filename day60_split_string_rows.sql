-- Day 60: 쉼표로 이어진 문자열을 행으로 펼치기 (문자열 분리)
-- 목표: 'SQL,Python,Excel' 처럼 한 칸에 여러 값이 들어 있는 열을 재귀 CTE 로 값마다 한 행씩 분리하고 집계한다.

-- 개념 설명
--   설계가 잘못되어 한 칸에 여러 값을 쉼표로 저장한 데이터를 만나는 경우가 있다. (예: 태그, 보유 기술)
--   SQLite 와 MySQL 모두에서 되는 방법은 재귀 CTE 로 '맨 앞 값을 떼고 나머지를 다시 처리'하는 것이다.
--   INSTR(문자열, ',') 로 첫 쉼표 위치를 찾고, SUBSTR 로 앞부분(값)과 뒷부분(나머지)을 나눈다.
--   처리하기 쉽게 문자열 끝에 쉼표를 하나 붙여 두면, 마지막 값도 같은 규칙으로 잘린다.
--   나머지가 빈 문자열이 되면 재귀를 멈춘다.
--   (MySQL 8 에서는 WITH RECURSIVE 의 열 타입 때문에 CAST(... AS CHAR(200)) 가 필요할 수 있다.)
--   분리한 뒤에는 일반 테이블처럼 GROUP BY, JOIN 을 쓸 수 있다.

DROP TABLE IF EXISTS members;

CREATE TABLE members (
    member_id INTEGER PRIMARY KEY,
    name      TEXT NOT NULL,   -- 이름
    skills    TEXT             -- 보유 기술 (쉼표 구분, 비어 있을 수 있음)
);

INSERT INTO members (member_id, name, skills) VALUES
    (1, '김민수', 'SQL,Python,Excel'),
    (2, '이서연', 'Python,R'),
    (3, '박지훈', 'SQL'),
    (4, '최유나', 'Excel,SQL,Tableau,Python'),
    (5, '정하늘', NULL);

-- 1) 쉼표 위치 확인: 첫 쉼표까지가 첫 번째 값
SELECT name,
       skills,
       INSTR(skills, ',')                    AS comma_pos,
       SUBSTR(skills, 1, INSTR(skills, ',') - 1) AS first_skill
FROM members
WHERE skills LIKE '%,%';

-- 2) 재귀 CTE 로 값마다 한 행씩 펼치기
WITH RECURSIVE split AS (
    -- 시작: 끝에 쉼표를 붙여 전체 문자열을 '나머지(rest)'로 둔다
    SELECT member_id,
           name,
           '' AS skill,
           skills || ',' AS rest
    FROM members
    WHERE skills IS NOT NULL

    UNION ALL

    -- 반복: 첫 쉼표 앞을 값으로 떼고, 뒤쪽을 새 나머지로 넘긴다
    SELECT member_id,
           name,
           SUBSTR(rest, 1, INSTR(rest, ',') - 1),
           SUBSTR(rest, INSTR(rest, ',') + 1)
    FROM split
    WHERE rest <> ''
)
SELECT member_id, name, skill
FROM split
WHERE skill <> ''          -- 시작 행(빈 값) 제외
ORDER BY member_id, skill;

-- 3) 기술별 보유 인원 수 (펼친 결과를 CTE 로 재사용)
WITH RECURSIVE split AS (
    SELECT member_id, '' AS skill, skills || ',' AS rest
    FROM members
    WHERE skills IS NOT NULL
    UNION ALL
    SELECT member_id,
           SUBSTR(rest, 1, INSTR(rest, ',') - 1),
           SUBSTR(rest, INSTR(rest, ',') + 1)
    FROM split
    WHERE rest <> ''
),
member_skill AS (
    SELECT member_id, skill FROM split WHERE skill <> ''
)
SELECT skill, COUNT(*) AS member_count
FROM member_skill
GROUP BY skill
ORDER BY member_count DESC, skill;

-- 4) 쉼표 개수로 보유 기술 수 세기 (분리 없이): 전체 길이 - 쉼표를 지운 길이 + 1
SELECT name,
       CASE WHEN skills IS NULL THEN 0
            ELSE LENGTH(skills) - LENGTH(REPLACE(skills, ',', '')) + 1
       END AS skill_count
FROM members
ORDER BY skill_count DESC, name;

-- 5) SQL 과 Python 을 모두 가진 사람 (펼친 뒤 HAVING 으로 조건 확인)
WITH RECURSIVE split AS (
    SELECT member_id, name, '' AS skill, skills || ',' AS rest
    FROM members
    WHERE skills IS NOT NULL
    UNION ALL
    SELECT member_id, name,
           SUBSTR(rest, 1, INSTR(rest, ',') - 1),
           SUBSTR(rest, INSTR(rest, ',') + 1)
    FROM split
    WHERE rest <> ''
)
SELECT name
FROM split
WHERE skill IN ('SQL', 'Python')
GROUP BY member_id, name
HAVING COUNT(DISTINCT skill) = 2
ORDER BY name;

-- 연습 문제
--   1) 2번 쿼리 결과에 '몇 번째 값인지'(seq) 열을 추가해 보세요. (시작 행 0, 반복할 때마다 +1)
--   2) 기술이 하나도 없는 사람(skills 가 NULL)까지 포함해, 사람별 기술 수를 0 포함으로 구해 보세요.
