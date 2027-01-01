-- Day 80: 트랜잭션 격리 수준과 쓰기 왜곡(write skew) (팬텀 읽기, 스냅샷, 충돌 물질화, 조건부 UPDATE, CHECK 제약)
-- 목표: 격리 수준별로 어떤 동시성 이상이 생기는지 이해하고, "둘 다 규칙을 확인했는데 규칙이 깨지는"
--       쓰기 왜곡을 재현한 뒤, 잠금 대상을 만들어 주는 방식으로 막는 패턴을 익힌다.

-- 개념 설명
--   동시성 이상 현상(격리 수준이 낮을수록 더 많이 허용)
--     더티 리드(dirty read)          : 다른 트랜잭션이 아직 COMMIT 하지 않은 값을 읽는다.
--     반복 불가능 읽기(non-repeatable): 같은 행을 두 번 읽었는데 중간에 남이 UPDATE/COMMIT 해서 값이 다르다.
--     팬텀 읽기(phantom)             : 같은 조건으로 두 번 조회했는데 남이 INSERT/DELETE 해서 행 집합이 다르다.
--     쓰기 왜곡(write skew)          : 두 트랜잭션이 같은 조건을 읽고 "서로 다른 행"을 수정해서,
--                                      각자는 규칙을 지켰는데 합쳐지면 규칙이 깨진다. (갱신 손실과 달리 같은 행을 안 건드린다)
--   표준 격리 수준과 허용되는 이상 (O = 발생 가능, X = 막힘)
--     READ UNCOMMITTED : 더티 O, 반복 불가 O, 팬텀 O
--     READ COMMITTED   : 더티 X, 반복 불가 O, 팬텀 O   (PostgreSQL·Oracle 기본값)
--     REPEATABLE READ  : 더티 X, 반복 불가 X, 팬텀 (표준은 O, MySQL InnoDB 는 일반 SELECT 를 스냅샷으로 읽어 대부분 X)
--                        (MySQL InnoDB 기본값). 단, 스냅샷 기반이라 쓰기 왜곡은 여전히 O.
--     SERIALIZABLE     : 모두 X (PostgreSQL 은 SSI 로 충돌 시 한쪽을 오류로 중단시킨다 → 앱이 재시도해야 함)
--   핵심: 스냅샷 격리(REPEATABLE READ 류)는 "읽은 행"만 보호하지 "읽은 조건(집합)"은 보호하지 못한다.
--         그래서 규칙이 "여러 행의 합계/개수"에 걸려 있으면 쓰기 왜곡이 생긴다.
--   해결책
--     1) SERIALIZABLE 로 올리고 실패 시 재시도한다.
--     2) SELECT ... FOR UPDATE 로 판단에 쓴 모든 행을 잠근다 (MySQL/PostgreSQL). 0건이면 팬텀은 못 막으므로 주의.
--     3) 충돌 물질화(materializing conflicts): 모두가 반드시 수정하는 "하나의 행"(집계 행·가드 행)을 만든다.
--        같은 행을 갱신하게 만들면 행 잠금 때문에 줄을 서게 되고, CHECK 제약으로 규칙도 DB 가 직접 지킨다.
--   [방언 차이]
--     SQLite 는 쓰기 트랜잭션이 한 번에 하나(DB 전체 잠금)라서 실제 격리 수준이 사실상 SERIALIZABLE 이다.
--       그래서 이 파일은 "세션 A, 세션 B 가 번갈아 실행되는 순서"를 한 연결 안에서 흉내 낸다. 결과를 결정하는 건 실행 순서다.
--     격리 수준 변경: MySQL/PostgreSQL  SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;  (SQLite 에는 없음)
--     CHECK 제약은 MySQL 8.0.16 부터 실제로 강제된다(그 이전 버전은 문법만 받고 무시).
--     UPDATE OR IGNORE 는 SQLite 전용이다. MySQL 은 UPDATE IGNORE, PostgreSQL 은 오류를 잡거나 WHERE 조건으로 대신한다.
--     같은 테이블을 서브쿼리로 읽으며 UPDATE 하면 MySQL 은 오류 1093 → (SELECT ... ) 를 파생 테이블로 한 번 감싸야 한다.
--     PostgreSQL READ COMMITTED 에서는 "조건부 UPDATE 한 문장"도 서로 다른 행을 고치면 동시에 통과할 수 있다(아래 3번 참고).

DROP TABLE IF EXISTS doctors;
DROP TABLE IF EXISTS wards;
DROP TABLE IF EXISTS tickets;

CREATE TABLE doctors (
    id      INTEGER PRIMARY KEY,
    name    TEXT NOT NULL,
    on_call INTEGER NOT NULL CHECK (on_call IN (0, 1))
);

INSERT INTO doctors (id, name, on_call) VALUES
(1, '김', 1),
(2, '이', 1),
(3, '박', 0);

-- 규칙: 당직 중인 의사는 항상 1명 이상이어야 한다. 당직 해제는 "현재 2명 이상일 때만" 허용한다.

-- 1) 쓰기 왜곡 재현: 김과 이가 동시에 당직 해제를 신청한다.
--    세션 A: BEGIN; SELECT COUNT(*) FROM doctors WHERE on_call = 1;   → 2 (나 말고 한 명 더 있네, 해제 OK)
--    세션 B: BEGIN; SELECT COUNT(*) FROM doctors WHERE on_call = 1;   → 2 (마찬가지)
--    둘 다 스냅샷에서 2 를 읽었으므로 각자 "서로 다른 행"을 수정한다.
UPDATE doctors SET on_call = 0 WHERE id = 1;   -- 세션 A 가 자기 행만 수정
UPDATE doctors SET on_call = 0 WHERE id = 2;   -- 세션 B 가 자기 행만 수정 (같은 행이 아니라서 충돌 감지가 안 됨)
--    세션 A, B: COMMIT;
SELECT COUNT(*) AS on_call_cnt FROM doctors WHERE on_call = 1;
-- 결과: 0   ← 규칙 위반! 어떤 순차 실행(A→B 또는 B→A)에서도 나올 수 없는 결과다.
--       A 가 먼저 끝났다면 B 의 확인 쿼리는 1 을 읽고 거절했을 것이다. (= 직렬화 가능하지 않다)

-- 2) 조건부 UPDATE 한 문장으로 "확인 + 변경"을 합치기 (SQLite 에서는 안전)
UPDATE doctors SET on_call = 1 WHERE id IN (1, 2);   -- 초기화
UPDATE doctors SET on_call = 0
WHERE id = 1 AND (SELECT COUNT(*) FROM doctors WHERE on_call = 1) >= 2;   -- 세션 A
SELECT changes() AS affected_a;
-- 결과: 1   ← 현재 2명이므로 해제 성공
UPDATE doctors SET on_call = 0
WHERE id = 2 AND (SELECT COUNT(*) FROM doctors WHERE on_call = 1) >= 2;   -- 세션 B
SELECT changes() AS affected_b;
-- 결과: 0   ← A 가 반영된 뒤라 현재 1명 → 조건 불충족, 거절
SELECT id, name, on_call FROM doctors ORDER BY id;
-- 결과: (1, 김, 0)
--       (2, 이, 1)
--       (3, 박, 0)
--   ※ SQLite 는 쓰기가 직렬이라 안전하지만, PostgreSQL READ COMMITTED / MySQL REPEATABLE READ 에서는
--     두 UPDATE 가 서로 다른 행을 잠그므로 동시에 서브쿼리를 평가해 둘 다 통과할 수 있다.
--     → 여러 DB 에서 통하는 해법은 아래 3번(충돌 물질화)이다.

-- 3) 충돌 물질화: "당직 인원 수"를 한 행에 저장하고 CHECK 로 규칙을 강제한다.
CREATE TABLE wards (
    id            INTEGER PRIMARY KEY,
    name          TEXT NOT NULL,
    on_call_cnt   INTEGER NOT NULL,
    min_required  INTEGER NOT NULL DEFAULT 1,
    CHECK (on_call_cnt >= min_required)
);

INSERT INTO wards (id, name, on_call_cnt) VALUES (1, '응급실', 2);

-- 모든 당직 해제는 반드시 이 한 행을 감소시킨다 → 두 세션이 같은 행을 갱신하므로 잠금으로 직렬화된다.
UPDATE OR IGNORE wards SET on_call_cnt = on_call_cnt - 1 WHERE id = 1;   -- 세션 A
SELECT changes() AS affected_a;
-- 결과: 1   (2 → 1)
UPDATE OR IGNORE wards SET on_call_cnt = on_call_cnt - 1 WHERE id = 1;   -- 세션 B
SELECT changes() AS affected_b;
-- 결과: 0   ← 1 → 0 이 되면 CHECK (on_call_cnt >= min_required) 위반이라 행이 무시됨
SELECT id, name, on_call_cnt FROM wards;
-- 결과: (1, 응급실, 1)
--   ※ UPDATE OR IGNORE 를 쓰지 않은 일반 UPDATE 는 CHECK 위반 오류로 문장이 실패한다.
--     (SQLite: "CHECK constraint failed: on_call_cnt >= min_required" / MySQL: 오류 3819)
--     앱은 이 오류를 "해제 불가" 로 번역해 사용자에게 보여주면 된다. 트랜잭션은 ROLLBACK 한다.

-- 4) 팬텀 읽기와 스냅샷: 접수 대기 티켓 수를 두 번 센다.
CREATE TABLE tickets (
    id     INTEGER PRIMARY KEY,
    status TEXT NOT NULL,
    title  TEXT NOT NULL
);
INSERT INTO tickets (id, status, title) VALUES
(1, 'pending', '로그인 오류'),
(2, 'pending', '결제 실패'),
(3, 'done',    '오타 수정');

--    세션 A (REPEATABLE READ 라면 첫 읽기 시점의 스냅샷을 계속 본다)
SELECT COUNT(*) AS first_read FROM tickets WHERE status = 'pending';
-- 결과: 2
CREATE TEMPORARY TABLE snapshot_a AS SELECT * FROM tickets;    -- 세션 A 의 스냅샷을 흉내 낸 복사본
INSERT INTO tickets (id, status, title) VALUES (4, 'pending', '알림 누락');   -- 세션 B 가 새 행을 넣고 COMMIT
SELECT COUNT(*) AS read_committed_second FROM tickets WHERE status = 'pending';
-- 결과: 3   ← READ COMMITTED: 매번 최신 커밋을 보므로 팬텀(유령 행)이 나타남
SELECT COUNT(*) AS snapshot_second FROM snapshot_a WHERE status = 'pending';
-- 결과: 2   ← REPEATABLE READ(스냅샷): 처음과 같은 2 를 본다

-- 5) 스냅샷이 2 를 보고 있는 A 가 "대기 티켓이 3개 미만이면 새 티켓 접수" 같은 규칙을 판단하면 어떻게 될까?
--    A 는 2 < 3 이라 접수하지만 실제로는 이미 3 건이다 → 쓰기 왜곡과 같은 원리다.
SELECT (SELECT COUNT(*) FROM snapshot_a WHERE status = 'pending') AS a_sees,
       (SELECT COUNT(*) FROM tickets    WHERE status = 'pending') AS real_cnt,
       CASE WHEN (SELECT COUNT(*) FROM snapshot_a WHERE status = 'pending')
                 <> (SELECT COUNT(*) FROM tickets WHERE status = 'pending')
            THEN '판단 근거가 낡음' ELSE '일치' END AS verdict;
-- 결과: (2, 3, 판단 근거가 낡음)
DROP TABLE snapshot_a;

-- 연습 문제
-- 1) 두 계좌 A(잔액 60), B(잔액 60)가 한 고객 소유이고 규칙은 "두 계좌 잔액 합계 >= 0" 이다.
--    세션 1 은 A 에서 100, 세션 2 는 B 에서 100 을 동시에 출금하려 한다(각자 합계 120 을 읽고 통과).
--    (a) 어떤 이상 현상인지 쓰고, (b) 3번처럼 고객 단위 집계 행(balance_total)과 CHECK 로 막는 테이블·UPDATE 문을 작성하시오.
-- 2) READ COMMITTED 와 REPEATABLE READ 중, 이 파일 4번의 "두 번째 COUNT" 결과가 같은 값으로 유지되는 쪽은 어디인가?
--    그럼에도 1번의 쓰기 왜곡을 막지 못하는 이유를 "읽은 행"과 "읽은 조건"이라는 표현을 써서 설명하고,
--    SERIALIZABLE 을 쓸 때 앱이 추가로 해야 할 일(재시도)을 한 문장으로 쓰시오.
