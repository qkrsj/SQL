-- Day 62: 외래 키의 삭제·수정 동작 (ON DELETE, ON UPDATE)
-- 목표: 부모 행을 지우거나 키를 바꿀 때 자식 행이 어떻게 처리되는지 CASCADE, SET NULL, RESTRICT 로 정한다.

-- 개념 설명
--   외래 키(FOREIGN KEY)는 자식 테이블의 값이 부모 테이블에 실제로 있도록 지켜 준다.
--   부모 행을 지우거나 키를 바꿀 때의 처리는 제약조건 뒤에 적어 둔다.
--     ON DELETE CASCADE  : 부모를 지우면 자식도 함께 지운다. (게시글 -> 댓글)
--     ON DELETE SET NULL : 부모를 지우면 자식은 남기고 외래 키만 NULL 로 바꾼다. (해당 컬럼이 NULL 허용이어야 함)
--     ON DELETE RESTRICT : 자식이 있으면 부모 삭제를 막는다. (생략했을 때도 결과적으로 삭제가 막힌다)
--     ON UPDATE CASCADE  : 부모의 키가 바뀌면 자식의 외래 키도 같이 바뀐다.
--   CASCADE 는 편하지만 한 번의 DELETE 로 많은 행이 사라질 수 있으니, 지우기 전에 영향받는 행 수를 먼저 확인한다.
-- 참고: SQLite 는 외래 키 검사가 기본으로 꺼져 있어 아래 PRAGMA 를 먼저 실행해야 한다.
--       MySQL 은 InnoDB 에서 기본으로 검사하므로 PRAGMA 줄만 빼고 실행한다.

PRAGMA foreign_keys = ON;   -- SQLite 전용

DROP TABLE IF EXISTS comments;
DROP TABLE IF EXISTS posts;
DROP TABLE IF EXISTS members;

CREATE TABLE members (
    member_id INTEGER PRIMARY KEY,
    nickname  VARCHAR(30) NOT NULL
);

CREATE TABLE posts (
    post_id   INTEGER PRIMARY KEY,
    member_id INTEGER,                       -- SET NULL 을 쓰므로 NULL 허용
    title     VARCHAR(100) NOT NULL,
    FOREIGN KEY (member_id) REFERENCES members (member_id)
        ON DELETE SET NULL                   -- 탈퇴해도 게시글은 남긴다
        ON UPDATE CASCADE
);

CREATE TABLE comments (
    comment_id INTEGER PRIMARY KEY,
    post_id    INTEGER NOT NULL,
    content    VARCHAR(200) NOT NULL,
    FOREIGN KEY (post_id) REFERENCES posts (post_id)
        ON DELETE CASCADE                    -- 게시글을 지우면 댓글도 지운다
);

INSERT INTO members (member_id, nickname) VALUES
    (1, '민수'),
    (2, '서연'),
    (3, '지훈');

INSERT INTO posts (post_id, member_id, title) VALUES
    (10, 1, 'SQL 공부 시작'),
    (11, 1, 'JOIN 정리'),
    (12, 2, '인덱스 질문'),
    (13, 3, '스터디 모집');

INSERT INTO comments (comment_id, post_id, content) VALUES
    (100, 10, '응원합니다'),
    (101, 10, '저도 시작했어요'),
    (102, 11, '정리 감사합니다'),
    (103, 12, '복합 인덱스를 보세요'),
    (104, 13, '참여할게요');

-- 1) 삭제 전에 영향 범위 확인: 게시글별 댓글 수
SELECT p.post_id, p.title, COUNT(c.comment_id) AS comment_count
FROM posts p
LEFT JOIN comments c ON c.post_id = p.post_id
GROUP BY p.post_id, p.title
ORDER BY p.post_id;

-- 2) ON DELETE CASCADE: 10번 게시글을 지우면 댓글 100, 101 도 함께 사라진다
DELETE FROM posts WHERE post_id = 10;

SELECT comment_id, post_id, content
FROM comments
ORDER BY comment_id;

-- 3) ON DELETE SET NULL: 1번 회원을 지워도 11번 게시글은 남고 작성자만 NULL
DELETE FROM members WHERE member_id = 1;

SELECT p.post_id, p.title, COALESCE(m.nickname, '탈퇴한 회원') AS writer
FROM posts p
LEFT JOIN members m ON m.member_id = p.member_id
ORDER BY p.post_id;

-- 4) ON UPDATE CASCADE: 회원 번호 2를 20으로 바꾸면 게시글의 member_id 도 20이 된다
UPDATE members SET member_id = 20 WHERE member_id = 2;

SELECT post_id, member_id, title
FROM posts
ORDER BY post_id;

-- 5) 외래 키 위반: 없는 게시글에는 댓글을 달 수 없다 (주석을 풀면 오류)
-- INSERT INTO comments (comment_id, post_id, content) VALUES (105, 999, '어디에 달리는 댓글?');

-- 연습 문제
--   1) comments 의 외래 키를 ON DELETE RESTRICT 로 바꿔 테이블을 다시 만들고, 댓글이 있는 게시글을 지워 보세요.
--   2) 13번 게시글을 지우기 전에, 함께 사라질 댓글 수를 SELECT 로 먼저 구해 보세요.
