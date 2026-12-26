-- Day 74: 유효 기간 이력 테이블 (SCD Type 2, valid_from·valid_to, 변경 반영, 시점 조회, 이력 정합성 검증)
-- 목표: 값이 바뀔 때 기존 행을 덮어쓰지 않고 "기존 행 종료 + 새 행 추가"로 이력을 남기는 SCD Type 2 패턴을 만들고,
--       특정 시점의 상태를 조회하며, 이력 사이의 빈 구간(gap)과 겹침(overlap)을 SQL 로 검증하는 방법을 익힌다.

-- 개념 설명
--   SCD(Slowly Changing Dimension) Type 2: 직원의 부서·연봉처럼 천천히 바뀌는 속성의 "과거 값"을 보존하는 모델링이다.
--     행마다 유효 기간 [valid_from, valid_to) 을 둔다. 반개구간(시작 포함, 끝 미포함)으로 잡으면
--     이전 행의 valid_to 와 다음 행의 valid_from 이 같은 날짜가 되어 빈틈도 겹침도 없이 이어붙는다.
--     현재 유효한 행은 valid_to IS NULL 로 표시한다(MySQL 에서는 '9999-12-31' 같은 센티널 값을 쓰기도 한다).
--   변경 반영은 반드시 한 트랜잭션에서 두 문장: ① 현재 행의 valid_to 를 변경일로 닫고 ② 새 행을 valid_from = 변경일로 추가.
--     둘 중 하나만 반영되면 "현재 행 0개" 또는 "현재 행 2개" 가 되므로 BEGIN ... COMMIT 으로 묶는다.
--   시점 조회(as-of): valid_from <= 기준일 AND (valid_to IS NULL OR 기준일 < valid_to)
--   정합성 검증: LEAD(valid_from) 로 같은 직원의 다음 행 시작일을 가져와 현재 행의 valid_to 와 비교한다.
--     다음 시작일 > valid_to → 빈 구간(gap), 다음 시작일 < valid_to → 겹침(overlap).
--   [방언 차이] 이 파일은 SQLite(윈도우 함수 3.25+) 기준이다. 날짜는 'YYYY-MM-DD' 문자열이라 문자열 비교가 곧 날짜 비교다.
--     MySQL 8 / PostgreSQL 에서도 같은 문법으로 동작하며(DATE 타입 사용 권장), 트랜잭션 시작은
--     MySQL 은 START TRANSACTION(또는 BEGIN), PostgreSQL 은 BEGIN 이다.

DROP TABLE IF EXISTS emp_history;

CREATE TABLE emp_history (
    id         INTEGER PRIMARY KEY,
    emp_id     INTEGER NOT NULL,
    dept       TEXT NOT NULL,
    salary     INTEGER NOT NULL,
    valid_from TEXT NOT NULL,
    valid_to   TEXT,                       -- NULL 이면 현재 유효한 행
    CHECK (valid_to IS NULL OR valid_from < valid_to)
);

-- 직원 1: 개발 4000 → 개발 4500(승급) → 기획 5000(부서 이동)
-- 직원 2: 영업 3500 → 영업 3800
-- 직원 3: 개발 4200 (변경 없음)
INSERT INTO emp_history (emp_id, dept, salary, valid_from, valid_to) VALUES
(1, '개발', 4000, '2023-01-01', '2024-03-01'),
(1, '개발', 4500, '2024-03-01', '2025-07-01'),
(1, '기획', 5000, '2025-07-01', NULL),
(2, '영업', 3500, '2023-06-01', '2024-09-01'),
(2, '영업', 3800, '2024-09-01', NULL),
(3, '개발', 4200, '2024-01-01', NULL);

-- 1) 현재 상태 조회: valid_to IS NULL 인 행이 곧 "현재 테이블"
SELECT emp_id, dept, salary, valid_from
FROM emp_history
WHERE valid_to IS NULL
ORDER BY emp_id;
-- 결과: (1, 기획, 5000, 2025-07-01)
--       (2, 영업, 3800, 2024-09-01)
--       (3, 개발, 4200, 2024-01-01)

-- 2) 시점 조회: 2024-06-15 에 각자 어느 부서에서 얼마를 받았나 (직원 2 의 첫 행은 2024-09-01 에 끝났으므로 포함)
SELECT emp_id, dept, salary
FROM emp_history
WHERE valid_from <= '2024-06-15'
  AND (valid_to IS NULL OR '2024-06-15' < valid_to)
ORDER BY emp_id;
-- 결과: (1, 개발, 4500)
--       (2, 영업, 3500)
--       (3, 개발, 4200)

-- 3) 시점 기준 부서별 인원·평균 연봉: 2025-01-01 기준
SELECT dept, COUNT(*) AS headcount, ROUND(AVG(salary), 1) AS avg_salary
FROM emp_history
WHERE valid_from <= '2025-01-01'
  AND (valid_to IS NULL OR '2025-01-01' < valid_to)
GROUP BY dept
ORDER BY dept;
-- 결과: (개발, 2, 4350.0)   ← 직원 1(4500), 직원 3(4200)
--       (영업, 1, 3800.0)

-- 4) 변경 반영 (SCD2 의 핵심): 직원 2 가 2025-10-01 에 연봉 4100 으로 인상
--    ① 현재 행 닫기 ② 새 행 추가 — 반드시 한 트랜잭션으로 묶는다.
BEGIN;
UPDATE emp_history SET valid_to = '2025-10-01'
WHERE emp_id = 2 AND valid_to IS NULL;
INSERT INTO emp_history (emp_id, dept, salary, valid_from, valid_to)
SELECT emp_id, dept, 4100, '2025-10-01', NULL
FROM emp_history
WHERE emp_id = 2 AND valid_to = '2025-10-01';   -- 방금 닫은 행에서 dept 를 그대로 가져온다(바뀌지 않은 속성 보존)
COMMIT;

-- 직원 3 은 2025-12-01 에 기획 부서로 이동(연봉 유지)
BEGIN;
UPDATE emp_history SET valid_to = '2025-12-01'
WHERE emp_id = 3 AND valid_to IS NULL;
INSERT INTO emp_history (emp_id, dept, salary, valid_from, valid_to)
SELECT emp_id, '기획', salary, '2025-12-01', NULL
FROM emp_history
WHERE emp_id = 3 AND valid_to = '2025-12-01';
COMMIT;

SELECT emp_id, dept, salary, valid_from, valid_to
FROM emp_history
WHERE emp_id IN (2, 3)
ORDER BY emp_id, valid_from;
-- 결과: (2, 영업, 3500, 2023-06-01, 2024-09-01)
--       (2, 영업, 3800, 2024-09-01, 2025-10-01)
--       (2, 영업, 4100, 2025-10-01, NULL)
--       (3, 개발, 4200, 2024-01-01, 2025-12-01)
--       (3, 기획, 4200, 2025-12-01, NULL)

-- 5) 변경 내역 보기: LAG 로 직전 행과 비교해 "무엇이 바뀌었는지" 출력
SELECT emp_id,
       valid_from AS changed_on,
       LAG(dept)   OVER (PARTITION BY emp_id ORDER BY valid_from) AS old_dept,
       dept        AS new_dept,
       LAG(salary) OVER (PARTITION BY emp_id ORDER BY valid_from) AS old_salary,
       salary      AS new_salary
FROM emp_history
ORDER BY emp_id, valid_from;
-- 결과(첫 행은 최초 입사라 old 가 NULL):
--       (1, 2023-01-01, NULL, 개발, NULL, 4000)
--       (1, 2024-03-01, 개발, 개발, 4000, 4500)
--       (1, 2025-07-01, 개발, 기획, 4500, 5000)
--       (2, 2023-06-01, NULL, 영업, NULL, 3500)
--       (2, 2024-09-01, 영업, 영업, 3500, 3800)
--       (2, 2025-10-01, 영업, 영업, 3800, 4100)
--       (3, 2024-01-01, NULL, 개발, NULL, 4200)
--       (3, 2025-12-01, 개발, 기획, 4200, 4200)

-- 6) 정합성 검증: 일부러 깨진 데이터(직원 9)를 넣고 gap / overlap 을 찾아낸다.
--    직원 9: 첫 행은 02-01 에 끝나는데 둘째 행이 02-10 에 시작(빈 구간 9일),
--            둘째 행은 03-01 에 끝나는데 셋째 행이 02-20 에 시작(9일 겹침)하도록 구성
INSERT INTO emp_history (emp_id, dept, salary, valid_from, valid_to) VALUES
(9, '영업', 3000, '2025-01-01', '2025-02-01'),
(9, '영업', 3200, '2025-02-10', '2025-03-01'),
(9, '영업', 3400, '2025-02-20', NULL);

SELECT emp_id, valid_to AS prev_end, next_from,
       CASE WHEN next_from > valid_to THEN 'GAP' ELSE 'OVERLAP' END AS problem
FROM (
    SELECT emp_id, valid_to,
           LEAD(valid_from) OVER (PARTITION BY emp_id ORDER BY valid_from) AS next_from
    FROM emp_history
) t
WHERE next_from IS NOT NULL
  AND (valid_to IS NULL OR next_from <> valid_to)   -- 닫히지 않은 행 뒤에 또 행이 있는 경우도 문제
ORDER BY emp_id, next_from;
-- 결과: (9, 2025-02-01, 2025-02-10, GAP)
--       (9, 2025-03-01, 2025-02-20, OVERLAP)
--   ※ 정상 데이터(직원 1~3)는 모든 행에서 next_from = valid_to 이므로 한 건도 나오지 않는다.
--   ※ valid_to 가 NULL 인데 뒤에 행이 더 있으면 CASE 가 'OVERLAP' 으로 분류한다(열린 행은 영원히 유효하다는 뜻이므로 겹침).

-- 7) "현재 행이 정확히 1개" 인지 검증: 0개 또는 2개 이상인 직원 찾기
SELECT emp_id, SUM(valid_to IS NULL) AS open_rows
FROM emp_history
GROUP BY emp_id
HAVING SUM(valid_to IS NULL) <> 1
ORDER BY emp_id;
-- 결과: (없음 — 직원 9 도 열린 행은 1개라 이 검사로는 통과한다)
--   ⇒ 열린 행 개수 검사와 gap/overlap 검사는 서로 다른 오류를 잡으므로 둘 다 필요하다.
--   ※ 실무에서는 PostgreSQL 의 EXCLUDE USING gist (daterange 겹침 방지) 나
--     부분 유니크 인덱스(SQLite·PostgreSQL: CREATE UNIQUE INDEX ... ON emp_history(emp_id) WHERE valid_to IS NULL)로
--     "열린 행은 직원당 1개" 를 DB 가 강제하게 한다. (MySQL 은 부분 인덱스가 없어 생성 열 + 유니크 인덱스로 우회)

-- 연습 문제
-- 1) 위 6)의 직원 9 데이터를 고치되, 삭제 없이 UPDATE 만으로 gap 과 overlap 을 모두 없애시오
--    (둘째 행의 시작과 끝을 인접 행에 맞춰 이어붙이는 방식). 수정 후 6)의 검증 쿼리가 0건이 되는지 확인하시오.
-- 2) 직원별로 "부서가 바뀐 적이 있는지"와 "부서가 바뀐 횟수", 그리고 "현재 부서에 머문 일수(2025-12-26 기준)"를
--    한 번에 구하시오. (힌트: LAG 로 이전 dept 와 다른 행을 세고, 현재 행의 julianday 차이를 쓴다. 직원 9 는 제외)
