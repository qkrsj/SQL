-- Day 56: 모두 만족하는 대상 찾기 (관계 나눗셈)
-- 목표: '목록의 항목을 전부 가진 대상'을 GROUP BY HAVING 과 NOT EXISTS 로 찾는다.

-- 개념 설명
--   관계 나눗셈: "필수 과목을 모두 들은 학생"처럼 '하나라도'가 아니라 '전부'를 묻는 문제다.
--   IN 의 한계: WHERE course IN (...) 은 목록 중 하나만 들어도 조회된다.
--   개수 비교: 필수 목록과 조인한 뒤, 학생별 COUNT(DISTINCT course) 가 필수 과목 수와 같은지 HAVING 으로 확인한다.
--   이중 NOT EXISTS: "내가 안 들은 필수 과목이 하나도 없다"라고 뒤집어 표현하는 방법이다.
--   주의: 필수 목록이 비어 있으면 조인 방식은 0행, NOT EXISTS 방식은 모든 학생을 돌려준다.

DROP TABLE IF EXISTS enrollments;
DROP TABLE IF EXISTS required_courses;
DROP TABLE IF EXISTS students;

CREATE TABLE students (
    id   INTEGER PRIMARY KEY,
    name VARCHAR(20) NOT NULL
);

CREATE TABLE required_courses (
    course VARCHAR(20) PRIMARY KEY
);

CREATE TABLE enrollments (
    student_id INTEGER NOT NULL,
    course     VARCHAR(20) NOT NULL,
    PRIMARY KEY (student_id, course)
);

INSERT INTO students (id, name) VALUES
    (1, '김하나'),
    (2, '이두리'),
    (3, '박세영'),
    (4, '최넷');

INSERT INTO required_courses (course) VALUES
    ('SQL'),
    ('Python'),
    ('통계');

INSERT INTO enrollments (student_id, course) VALUES
    (1, 'SQL'), (1, 'Python'), (1, '통계'),
    (2, 'SQL'), (2, 'Python'),
    (3, 'SQL'), (3, 'Python'), (3, '통계'), (3, '디자인'),
    (4, '디자인');

-- 1) 비교용: 필수 과목을 '하나라도' 들은 학생
SELECT DISTINCT s.id, s.name
FROM students s
JOIN enrollments e ON e.student_id = s.id
WHERE e.course IN (SELECT course FROM required_courses)
ORDER BY s.id;

-- 2) 필수 과목을 '모두' 들은 학생: 개수 비교
SELECT s.id, s.name
FROM students s
JOIN enrollments e      ON e.student_id = s.id
JOIN required_courses r ON r.course = e.course
GROUP BY s.id, s.name
HAVING COUNT(DISTINCT e.course) = (SELECT COUNT(*) FROM required_courses)
ORDER BY s.id;

-- 3) 같은 결과: 이중 NOT EXISTS
SELECT s.id, s.name
FROM students s
WHERE NOT EXISTS (
    SELECT 1
    FROM required_courses r
    WHERE NOT EXISTS (
        SELECT 1
        FROM enrollments e
        WHERE e.student_id = s.id
          AND e.course = r.course
    )
)
ORDER BY s.id;

-- 4) 누가 어떤 필수 과목을 빠뜨렸는지 확인 (CROSS JOIN 으로 모든 조합 생성)
SELECT s.name, r.course AS missing_course
FROM students s
CROSS JOIN required_courses r
LEFT JOIN enrollments e
       ON e.student_id = s.id AND e.course = r.course
WHERE e.student_id IS NULL
ORDER BY s.id, r.course;

-- 5) 학생별 필수 과목 이수 현황 (한 과목도 안 들은 학생은 0)
SELECT s.name,
       COUNT(r.course) AS done,
       (SELECT COUNT(*) FROM required_courses) AS total
FROM students s
LEFT JOIN enrollments e      ON e.student_id = s.id
LEFT JOIN required_courses r ON r.course = e.course
GROUP BY s.id, s.name
ORDER BY s.id;

-- 6) 필수 과목만 '정확히' 들은 학생 (다른 과목 없음)
SELECT s.id, s.name
FROM students s
JOIN enrollments e           ON e.student_id = s.id
LEFT JOIN required_courses r ON r.course = e.course
GROUP BY s.id, s.name
HAVING COUNT(*) = COUNT(r.course)
   AND COUNT(r.course) = (SELECT COUNT(*) FROM required_courses)
ORDER BY s.id;

-- 연습 문제
--   1) 필수 과목 중 딱 한 과목만 남은 학생의 이름과 남은 과목을 구해 보세요.
--   2) 3번 학생(박세영)이 들은 과목을 모두 들은 다른 학생을 NOT EXISTS 로 찾아보세요.
