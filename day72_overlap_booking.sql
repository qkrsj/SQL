-- Day 72: 겹치는 기간 찾기와 이중 예약 방지 (구간 겹침 조건, 셀프 조인, 구간 병합, 트리거 검증)
-- 목표: 객실 예약처럼 [시작, 끝) 구간을 가진 데이터에서 겹침을 찾아내고, 겹친 구간을 하나로 병합하고,
--       애초에 겹치는 예약이 들어오지 못하게 트리거로 막는다.

-- 개념 설명
--   구간 겹침 조건 (가장 중요): 두 구간 A, B 가 겹친다  ⇔  A.start < B.end  AND  B.start < A.end
--     - "어느 한쪽이 완전히 앞/뒤에 있는 경우의 부정"이라서 포함·부분 겹침·동일 구간을 모두 한 식으로 잡는다.
--     - 끝 날짜는 체크아웃 날(미포함)로 정한다. 즉 [시작, 끝) 반개구간. 앞 손님 체크아웃 = 다음 손님 체크인이면
--       겹치지 않는다. (부등호에 = 를 넣으면 이런 "붙어 있는" 예약을 잘못 겹침으로 본다.)
--   셀프 조인으로 쌍 찾기: a.id < b.id 조건으로 (A,B)/(B,A) 중복과 자기 자신과의 비교를 제거한다.
--   구간 병합: 시작일 순으로 정렬한 뒤 "앞선 행들의 끝 날짜 최댓값"과 비교해 새 묶음의 시작인지 표시하고,
--             누적합(SUM OVER)으로 묶음 번호를 만든 다음 GROUP BY 로 MIN(start), MAX(end) 를 구한다.
--             (바로 앞 행이 아니라 "지금까지의 최댓값"과 비교해야 긴 구간에 포함된 짧은 구간을 올바르게 처리한다.)
--   트리거 검증: BEFORE INSERT 트리거에서 겹치는 행이 있으면 RAISE(ABORT, 메시지)로 입력을 막는다.
--                UPDATE 도 같은 규칙을 적용해야 하며, 이때는 자기 자신(NEW.id)을 비교 대상에서 빼야 한다.
--   [방언 차이] 날짜는 'YYYY-MM-DD' 문자열이면 사전순 비교가 날짜순과 같아서 SQLite·MySQL 모두 비교 가능하다.
--     - 날짜 차이 일수: SQLite julianday(a) - julianday(b) / MySQL DATEDIFF(a, b)
--     - 윈도우 함수 MAX(...) OVER (... ROWS BETWEEN ...): SQLite 3.25+, MySQL 8.0+
--     - 트리거 오류 발생: SQLite RAISE(ABORT, '메시지') / MySQL 은 BEFORE INSERT 트리거 안에서
--       SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '메시지' 를 사용한다.
--     - PostgreSQL 은 범위 타입 daterange 와 EXCLUDE USING gist 제약으로 선언만 하면 겹침을 막을 수 있다.
--   실무 주의: 트리거는 "한 번에 한 행" 검사이므로, 동시에 두 연결이 같은 구간을 넣는 경쟁 상태까지는 못 막는다.
--             그런 환경에서는 트랜잭션·잠금(또는 위 PostgreSQL 제약)을 함께 써야 한다.

DROP TRIGGER IF EXISTS trg_no_overlap_ins;
DROP TRIGGER IF EXISTS trg_no_overlap_upd;
DROP TABLE IF EXISTS bookings;

CREATE TABLE bookings (
    id         INTEGER PRIMARY KEY,
    room       TEXT NOT NULL,
    guest      TEXT NOT NULL,
    start_date TEXT NOT NULL,   -- 체크인 (포함)
    end_date   TEXT NOT NULL,   -- 체크아웃 (미포함)
    CHECK (start_date < end_date)
);

INSERT INTO bookings (id, room, guest, start_date, end_date) VALUES
(1, 'R101', 'kim',   '2026-01-01', '2026-01-04'),
(2, 'R101', 'lee',   '2026-01-03', '2026-01-06'),
(3, 'R101', 'park',  '2026-01-06', '2026-01-08'),
(4, 'R102', 'choi',  '2026-01-02', '2026-01-05'),
(5, 'R102', 'jung',  '2026-01-04', '2026-01-07'),
(6, 'R102', 'han',   '2026-01-05', '2026-01-06'),
(7, 'R103', 'yoon',  '2026-01-10', '2026-01-12');

-- 1) 겹치는 예약 쌍 찾기 (3번 park 은 2번 lee 의 체크아웃 날 입실이므로 겹치지 않는다)
SELECT a.room, a.id AS id_a, a.guest AS guest_a, b.id AS id_b, b.guest AS guest_b
FROM bookings a
JOIN bookings b
  ON a.room = b.room
 AND a.id < b.id
 AND a.start_date < b.end_date
 AND b.start_date < a.end_date
ORDER BY a.room, a.id, b.id;
-- 결과: (R101, 1, kim,  2, lee)
--       (R102, 4, choi, 5, jung)
--       (R102, 5, jung, 6, han)
--       ※ 4번(01-02~01-05)과 6번(01-05~01-06)은 붙어 있을 뿐 겹치지 않아 쌍에 없다.

-- 2) 예약별로 "다른 예약과 겹치는 개수" 세기 (겹침 없는 예약도 0 으로 보이게 LEFT JOIN)
SELECT a.id, a.room, a.guest, COUNT(b.id) AS conflicts
FROM bookings a
LEFT JOIN bookings b
  ON a.room = b.room
 AND a.id <> b.id
 AND a.start_date < b.end_date
 AND b.start_date < a.end_date
GROUP BY a.id
ORDER BY a.id;
-- 결과: (1, R101, kim, 1)
--       (2, R101, lee, 1)
--       (3, R101, park, 0)
--       (4, R102, choi, 1)
--       (5, R102, jung, 2)
--       (6, R102, han, 1)
--       (7, R103, yoon, 0)

-- 3) 새 예약이 들어갈 수 있는지 미리 확인: R101 에 2026-01-08 ~ 2026-01-10 을 넣어도 되는가?
--    겹치는 행이 하나도 없으면 NOT EXISTS 가 참이다.
SELECT NOT EXISTS (
    SELECT 1 FROM bookings
    WHERE room = 'R101'
      AND start_date < '2026-01-10'   -- 새 예약의 end
      AND '2026-01-08' < end_date     -- 새 예약의 start
) AS available;
-- 결과: (1)   ← 3번 park 이 01-08 에 체크아웃하므로 가능
--       같은 방에 '2026-01-07' ~ '2026-01-10' 이면 3번과 겹쳐 0 이 된다.

-- 4) 겹치는 예약을 하나의 "점유 구간"으로 병합하기
--    prev_max_end : 같은 방에서 앞선 행들의 end_date 최댓값 (첫 행은 NULL)
--    new_block    : 앞선 구간들과 이어지지 않으면 1 (시작일이 prev_max_end 이상이면 새 묶음)
WITH flagged AS (
    SELECT id, room, start_date, end_date,
           CASE
               WHEN MAX(end_date) OVER (
                        PARTITION BY room
                        ORDER BY start_date, id
                        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
                    ) > start_date
               THEN 0 ELSE 1
           END AS new_block
    FROM bookings
),
numbered AS (
    SELECT *, SUM(new_block) OVER (PARTITION BY room ORDER BY start_date, id) AS block_no
    FROM flagged
)
SELECT room, block_no,
       MIN(start_date) AS block_start,
       MAX(end_date)   AS block_end,
       COUNT(*)        AS n_bookings
FROM numbered
GROUP BY room, block_no
ORDER BY room, block_no;
-- 결과: (R101, 1, 2026-01-01, 2026-01-06, 2)   ← kim + lee 병합
--       (R101, 2, 2026-01-06, 2026-01-08, 1)   ← park (붙어 있지만 겹치지 않아 별도)
--       (R102, 1, 2026-01-02, 2026-01-07, 3)   ← choi + jung + han 이 하나로 이어짐
--       (R103, 1, 2026-01-10, 2026-01-12, 1)

-- 5) 병합 결과로 방별 "실제 점유 일수" 구하기 (겹친 날을 중복으로 세지 않는다)
WITH flagged AS (
    SELECT id, room, start_date, end_date,
           CASE
               WHEN MAX(end_date) OVER (
                        PARTITION BY room ORDER BY start_date, id
                        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
                    ) > start_date
               THEN 0 ELSE 1
           END AS new_block
    FROM bookings
),
numbered AS (
    SELECT *, SUM(new_block) OVER (PARTITION BY room ORDER BY start_date, id) AS block_no
    FROM flagged
),
blocks AS (
    SELECT room, block_no, MIN(start_date) AS s, MAX(end_date) AS e
    FROM numbered
    GROUP BY room, block_no
)
SELECT room,
       CAST(SUM(julianday(e) - julianday(s)) AS INTEGER) AS occupied_nights
FROM blocks
GROUP BY room
ORDER BY room;
-- 결과: (R101, 7)   ← 5박 + 2박. 단순히 예약 길이를 더하면 3+3+2=8 로 하루가 중복 계산된다.
--       (R102, 5)   ← 단순 합은 3+3+1=7
--       (R103, 2)

-- 6) 겹침 방지 트리거 (INSERT 와 UPDATE 모두)
CREATE TRIGGER trg_no_overlap_ins
BEFORE INSERT ON bookings
WHEN EXISTS (
    SELECT 1 FROM bookings
    WHERE room = NEW.room
      AND start_date < NEW.end_date
      AND NEW.start_date < end_date
)
BEGIN
    SELECT RAISE(ABORT, '이미 예약된 기간과 겹칩니다');
END;

CREATE TRIGGER trg_no_overlap_upd
BEFORE UPDATE OF room, start_date, end_date ON bookings
WHEN EXISTS (
    SELECT 1 FROM bookings
    WHERE room = NEW.room
      AND id <> NEW.id            -- 자기 자신은 제외해야 한다
      AND start_date < NEW.end_date
      AND NEW.start_date < end_date
)
BEGIN
    SELECT RAISE(ABORT, '이미 예약된 기간과 겹칩니다');
END;

-- 정상 입력: R103 의 yoon 이 01-12 에 나가므로 01-12 입실은 가능
INSERT INTO bookings (id, room, guest, start_date, end_date) VALUES (8, 'R103', 'seo', '2026-01-12', '2026-01-14');
-- 아래는 겹치므로 "이미 예약된 기간과 겹칩니다" 오류로 거부된다. (실행하면 스크립트가 멈추므로 주석 처리)
-- INSERT INTO bookings (id, room, guest, start_date, end_date) VALUES (9, 'R103', 'oh', '2026-01-13', '2026-01-15');
-- 아래 UPDATE 도 8번을 yoon 과 겹치게 만들어서 거부된다.
-- UPDATE bookings SET start_date = '2026-01-11' WHERE id = 8;
-- 겹치지 않는 변경(1일 연장)은 자기 자신 제외 덕분에 통과한다.
UPDATE bookings SET end_date = '2026-01-15' WHERE id = 8;

SELECT id, room, guest, start_date, end_date FROM bookings WHERE room = 'R103' ORDER BY start_date;
-- 결과: (7, R103, yoon, 2026-01-10, 2026-01-12)
--       (8, R103, seo,  2026-01-12, 2026-01-15)

-- 참고: 기존에 이미 겹친 데이터(1·2번)는 트리거가 소급해서 막지 못한다. 1) 번 쿼리로 먼저 정리한 뒤 트리거를 건다.

-- 연습 문제
-- 1) 2026-01-04 ~ 2026-01-06 기간(체크아웃 미포함)과 겹치는 예약을 모든 방에서 찾아 주세요.
--    (id, room, guest 를 id 순으로)
-- 2) 방별로 "동시에 가장 많이 겹친 예약 수"(최대 동시 예약 수)를 구하세요. 이중 예약이 없다면 모든 방이 1 입니다.
--    (힌트: 각 예약의 start_date 를 기준 시각으로 잡고, 그 시각을 포함하는 같은 방 예약 수를 센 뒤 방별 MAX)
--    트리거 걸기 전 데이터(1~7번) 기준으로 답을 확인하세요.

-- 정답 예시
-- 1) SELECT id, room, guest FROM bookings
--    WHERE start_date < '2026-01-06' AND '2026-01-04' < end_date
--    ORDER BY id;
--    결과: (2, R101, lee), (4, R102, choi), (5, R102, jung), (6, R102, han)
--    ※ 1번 kim 은 01-04 에 체크아웃하므로 겹치지 않는다. 특정 방만 보려면 room = 'R101' 을 추가한다.
-- 2) SELECT a.room, MAX(cnt) AS max_concurrent
--    FROM (
--        SELECT a.room, a.id,
--               (SELECT COUNT(*) FROM bookings b
--                WHERE b.room = a.room
--                  AND b.start_date <= a.start_date AND a.start_date < b.end_date) AS cnt
--        FROM bookings a
--    ) a
--    GROUP BY a.room
--    ORDER BY a.room;
--    결과: (R101, 2), (R102, 2), (R103, 1)
