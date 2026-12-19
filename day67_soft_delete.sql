-- Day 67: 지우지 않고 지운 것처럼 처리하기 (논리 삭제, Soft Delete)
-- 목표: 행을 실제로 DELETE 하지 않고 "삭제됨" 표시만 남겨 복구·이력 관리가 가능하게 하는 방법을 익힌다.

-- 개념 설명
--   물리 삭제: DELETE 로 행을 진짜 없앤다. 되돌릴 수 없고 이력도 남지 않는다.
--   논리 삭제: deleted_at 같은 열에 삭제 시각을 기록하고, 조회할 때 걸러낸다.
--     - 삭제 = UPDATE ... SET deleted_at = 시각
--     - 복구 = UPDATE ... SET deleted_at = NULL
--     - 조회 = WHERE deleted_at IS NULL (NULL 비교는 = 가 아니라 IS NULL 이다)
--   조건을 매번 빠뜨리기 쉬우므로 VIEW 로 "살아 있는 행만" 보여 주면 안전하다.
--   주의: 논리 삭제된 행도 UNIQUE 제약에는 계속 걸린다. (같은 이메일로 재가입 문제)
--   아래 예제는 SQLite·MySQL 공통 문법이다. (시각은 문자열로 직접 넣는다.)

DROP VIEW IF EXISTS active_members;
DROP TABLE IF EXISTS members;

CREATE TABLE members (
    id         INTEGER PRIMARY KEY,
    name       VARCHAR(20) NOT NULL,
    email      VARCHAR(50) NOT NULL,
    deleted_at VARCHAR(19)            -- NULL 이면 정상, 값이 있으면 삭제된 회원
);

INSERT INTO members (id, name, email) VALUES
    (1, '김민수', 'minsu@example.com'),
    (2, '이서연', 'seoyeon@example.com'),
    (3, '박지훈', 'jihun@example.com'),
    (4, '최유진', 'yujin@example.com');

-- 1) 논리 삭제: DELETE 대신 UPDATE
UPDATE members SET deleted_at = '2026-12-19 09:00:00' WHERE id = 2;
UPDATE members SET deleted_at = '2026-12-19 09:05:00' WHERE id = 4;

-- 2) 살아 있는 회원만 조회
SELECT id, name FROM members WHERE deleted_at IS NULL ORDER BY id;
-- 결과: 1 김민수, 3 박지훈

-- 3) 함정: = NULL 은 아무 행도 찾지 못한다 (NULL 비교는 항상 UNKNOWN)
SELECT COUNT(*) AS wrong_count FROM members WHERE deleted_at = NULL;
-- 결과: 0

-- 4) 삭제된 회원만 조회 (휴지통 보기)
SELECT id, name, deleted_at FROM members WHERE deleted_at IS NOT NULL ORDER BY deleted_at;
-- 결과: 2 이서연, 4 최유진

-- 5) 복구: deleted_at 을 다시 NULL 로
UPDATE members SET deleted_at = NULL WHERE id = 2;
SELECT id, name FROM members WHERE deleted_at IS NULL ORDER BY id;
-- 결과: 1, 2, 3 (이서연이 돌아왔다)

-- 6) 뷰로 안전하게: 앞으로는 이 뷰만 조회하면 삭제 조건을 빠뜨릴 일이 없다
CREATE VIEW active_members AS
SELECT id, name, email FROM members WHERE deleted_at IS NULL;

SELECT COUNT(*) AS active_cnt FROM active_members;
-- 결과: 3

-- 7) 한 번에 전체 현황: 정상/삭제 인원 세기
SELECT
    SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END)     AS active_cnt,
    SUM(CASE WHEN deleted_at IS NOT NULL THEN 1 ELSE 0 END) AS deleted_cnt
FROM members;
-- 결과: active_cnt 3, deleted_cnt 1

-- 8) 보관 기간이 지난 행만 물리 삭제 (정리 작업)
--    삭제된 지 오래된 행만 진짜로 지운다.
DELETE FROM members
WHERE deleted_at IS NOT NULL AND deleted_at < '2026-12-19 09:01:00';
SELECT COUNT(*) AS remaining FROM members;
-- 결과: 4 (id 4 는 09:05 에 삭제됐으므로 보관 중. 위 조건에 걸리는 행은 현재 없음)

-- 연습 문제
-- 1) 박지훈(id = 3) 회원을 논리 삭제한 뒤, 정상 회원 이름만 조회해 보세요.
-- 2) 삭제되지 않은 회원 중 이메일이 'y'로 시작하는 회원의 수를 구해 보세요. (LIKE 사용)
