-- Day 53: 겹치는 기간 찾기 (예약 충돌)
-- 목표: 시작·종료 시각이 있는 데이터에서 서로 겹치는 구간을 찾고, 새 예약이 가능한지 확인한다.

-- 개념 설명
--   겹침 조건: 두 구간 A, B 는 'A 시작 < B 종료' 이면서 'B 시작 < A 종료' 이면 겹친다.
--             부분 겹침, 완전히 포함되는 경우, 똑같은 구간이 이 한 줄로 모두 걸러진다.
--   경계 처리: 종료 시각은 포함하지 않는다고 본다. 10:00에 끝나는 예약과 10:00에 시작하는 예약은 겹치지 않는다.
--             그래서 <= 가 아니라 < 를 쓴다.
--   셀프 조인: 같은 테이블을 a, b 로 두 번 읽어 비교한다. a.id < b.id 로 자기 자신과 중복 쌍을 뺀다.
--   같은 자원끼리만: 회의실이 다르면 시간이 같아도 충돌이 아니므로 a.room = b.room 조건이 필요하다.

DROP TABLE IF EXISTS reservations;

CREATE TABLE reservations (
    id       INTEGER PRIMARY KEY,
    room     VARCHAR(10) NOT NULL,
    user_name VARCHAR(20) NOT NULL,
    start_at DATETIME    NOT NULL,
    end_at   DATETIME    NOT NULL,
    CHECK (start_at < end_at)
);

INSERT INTO reservations (id, room, user_name, start_at, end_at) VALUES
    (1, 'A', '김민수', '2026-03-02 09:00:00', '2026-03-02 10:00:00'),
    (2, 'A', '이서연', '2026-03-02 10:00:00', '2026-03-02 11:30:00'),
    (3, 'A', '박지훈', '2026-03-02 11:00:00', '2026-03-02 12:00:00'),
    (4, 'A', '최유나', '2026-03-02 14:00:00', '2026-03-02 17:00:00'),
    (5, 'A', '정하늘', '2026-03-02 15:00:00', '2026-03-02 16:00:00'),
    (6, 'B', '한지민', '2026-03-02 09:30:00', '2026-03-02 11:00:00'),
    (7, 'B', '오세훈', '2026-03-02 13:00:00', '2026-03-02 14:00:00'),
    (8, 'C', '윤아름', '2026-03-02 10:00:00', '2026-03-02 12:00:00');

-- 1) 같은 회의실에서 서로 겹치는 예약 쌍 찾기
SELECT a.room,
       a.id AS first_id,  a.user_name AS first_user,
       b.id AS second_id, b.user_name AS second_user
FROM reservations a
JOIN reservations b
  ON  a.room = b.room
  AND a.id < b.id
  AND a.start_at < b.end_at
  AND b.start_at < a.end_at
ORDER BY a.room, a.id, b.id;

-- 2) 겹치는 시간대 구하기: 늦은 시작 시각 ~ 이른 종료 시각
SELECT a.room, a.id AS first_id, b.id AS second_id,
       CASE WHEN a.start_at > b.start_at THEN a.start_at ELSE b.start_at END AS overlap_start,
       CASE WHEN a.end_at   < b.end_at   THEN a.end_at   ELSE b.end_at   END AS overlap_end
FROM reservations a
JOIN reservations b
  ON  a.room = b.room
  AND a.id < b.id
  AND a.start_at < b.end_at
  AND b.start_at < a.end_at
ORDER BY a.room, a.id, b.id;

-- 3) 새 예약(B 회의실, 11:00 ~ 13:00)과 충돌하는 예약이 있는지 확인
--    결과가 한 행도 없으면 예약할 수 있다.
SELECT id, user_name, start_at, end_at
FROM reservations
WHERE room = 'B'
  AND start_at < '2026-03-02 13:00:00'
  AND end_at   > '2026-03-02 11:00:00';

-- 4) 11:00 ~ 12:00 에 비어 있는 회의실 찾기 (NOT EXISTS)
SELECT r.room
FROM (SELECT DISTINCT room FROM reservations) r
WHERE NOT EXISTS (
    SELECT 1
    FROM reservations x
    WHERE x.room = r.room
      AND x.start_at < '2026-03-02 12:00:00'
      AND x.end_at   > '2026-03-02 11:00:00'
)
ORDER BY r.room;

-- 5) 각 예약이 시작되는 순간에 동시에 사용 중인 회의실 예약 수
SELECT p.start_at AS check_time,
       COUNT(DISTINCT r.id) AS in_use
FROM reservations p
JOIN reservations r
  ON  r.start_at <= p.start_at
  AND p.start_at <  r.end_at
GROUP BY p.start_at
ORDER BY p.start_at;

-- 연습 문제
-- 문제 1) 다른 예약과 한 번이라도 겹치는 예약의 목록(id, room, user_name)을 구해 보세요.
--        (힌트: EXISTS 안에서 o.id <> r.id 와 겹침 조건을 함께 씁니다)
-- 문제 2) 회의실별로 겹치는 예약 쌍이 몇 개인지 세어 보세요. 겹침이 없는 회의실은 빠져도 됩니다.
--        (힌트: 1번 쿼리에 GROUP BY a.room 과 COUNT(*) 를 씁니다)
