-- Day 65: 원하는 순서대로 정렬하기 (ORDER BY 와 CASE)
-- 목표: 가나다순·숫자순이 아닌, 업무에서 정한 순서로 결과를 정렬한다.

-- 개념 설명
--   ORDER BY 에는 열 이름뿐 아니라 CASE 같은 계산식도 쓸 수 있다.
--     ORDER BY CASE status WHEN '접수' THEN 1 WHEN '처리중' THEN 2 ELSE 3 END
--   위 식은 상태마다 번호를 매기고, 그 번호 순서로 정렬한다.
--   NULL 은 SQLite 와 MySQL 에서 오름차순일 때 맨 앞에 온다.
--   맨 뒤로 보내려면 (열 IS NULL) 을 먼저 정렬 기준으로 쓴다. (거짓 0, 참 1)
--   순서가 자주 바뀌거나 여러 곳에서 쓰이면 순서표(별도 테이블)를 만들어 조인한다.

DROP TABLE IF EXISTS tickets;
DROP TABLE IF EXISTS priority_order;

CREATE TABLE tickets (
    ticket_id INTEGER PRIMARY KEY,
    title     VARCHAR(30) NOT NULL,
    priority  VARCHAR(10) NOT NULL,
    status    VARCHAR(10) NOT NULL,
    due_date  DATE
);

INSERT INTO tickets (ticket_id, title, priority, status, due_date) VALUES
    (1, '로그인 오류', '긴급', '처리중', '2026-12-18'),
    (2, '화면 글자 깨짐', '낮음', '접수', NULL),
    (3, '결제 실패', '긴급', '접수', '2026-12-17'),
    (4, '검색 속도 개선', '보통', '완료', '2026-12-10'),
    (5, '알림 누락', '높음', '접수', '2026-12-20'),
    (6, '도움말 수정', '낮음', '완료', NULL),
    (7, '파일 업로드 오류', '높음', '처리중', NULL);

-- 1) 글자 순서로 정렬하면 업무상 중요도와 다르게 나온다
SELECT ticket_id, title, priority
FROM tickets
ORDER BY priority, ticket_id;

-- 2) CASE 로 중요도 순서를 직접 정한다
SELECT ticket_id, title, priority
FROM tickets
ORDER BY CASE priority
             WHEN '긴급' THEN 1
             WHEN '높음' THEN 2
             WHEN '보통' THEN 3
             ELSE 4
         END,
         ticket_id;

-- 3) 마감일이 빠른 순서로, 마감일이 없는(NULL) 건은 맨 뒤에 둔다
SELECT ticket_id, title, due_date
FROM tickets
ORDER BY (due_date IS NULL), due_date, ticket_id;

-- 4) 특정 값만 맨 위로 올린다: '처리중' 먼저, 나머지는 번호순
SELECT ticket_id, title, status
FROM tickets
ORDER BY CASE WHEN status = '처리중' THEN 0 ELSE 1 END,
         ticket_id;

-- 5) 순서표를 만들어 조인한다. 순서를 바꿀 때 이 표만 고치면 된다
CREATE TABLE priority_order (
    priority VARCHAR(10) PRIMARY KEY,
    sort_no  INTEGER NOT NULL
);

INSERT INTO priority_order (priority, sort_no) VALUES
    ('긴급', 1), ('높음', 2), ('보통', 3), ('낮음', 4);

SELECT t.ticket_id, t.title, t.priority, t.status, t.due_date
FROM tickets t
INNER JOIN priority_order p ON p.priority = t.priority
WHERE t.status <> '완료'
ORDER BY p.sort_no, (t.due_date IS NULL), t.due_date, t.ticket_id;

-- 6) 그룹 결과에도 같은 순서를 적용할 수 있다
SELECT p.priority, COUNT(t.ticket_id) AS ticket_count
FROM priority_order p
LEFT JOIN tickets t ON t.priority = p.priority
GROUP BY p.priority, p.sort_no
ORDER BY p.sort_no;

-- 연습 문제
--   1) 상태를 '접수' → '처리중' → '완료' 순서로 정렬하고, 같은 상태 안에서는 중요도가 높은 건부터 조회해 보세요.
--   2) 마감일이 없는 건을 맨 앞에 두고, 나머지는 마감일이 늦은 순서로 조회해 보세요.
