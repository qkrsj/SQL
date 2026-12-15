-- Day 63: 생성 열 (Generated Column)
-- 목표: 다른 열로 계산되는 값을 테이블에 정의해 두고, 계산식을 매번 다시 쓰지 않고 조회한다.

-- 개념 설명
--   생성 열은 값을 직접 넣지 않고, 같은 행의 다른 열로 자동 계산되는 열이다.
--     열이름 자료형 GENERATED ALWAYS AS (계산식) VIRTUAL | STORED
--     VIRTUAL : 저장하지 않고 읽을 때 계산한다. (생략하면 VIRTUAL)
--     STORED  : 행을 넣거나 고칠 때 계산해서 저장한다.
--   원본 열이 바뀌면 생성 열의 값도 따라 바뀌므로, 두 값이 어긋날 일이 없다.
--   INSERT / UPDATE 에서 생성 열에 값을 직접 넣으면 오류가 난다.
--   계산식에는 같은 행의 열만 쓸 수 있다. (서브쿼리, 집계 함수, 현재 시각은 불가)
--   뷰(Day 16)와의 차이: 뷰는 SELECT 를 저장하고, 생성 열은 테이블의 열이라 인덱스를 걸 수 있다.
-- 참고: SQLite 3.31 이상, MySQL 5.7 이상에서 동작한다.

DROP TABLE IF EXISTS order_items;

CREATE TABLE order_items (
    item_id    INTEGER PRIMARY KEY,
    product    VARCHAR(30) NOT NULL,
    unit_price INTEGER NOT NULL,
    quantity   INTEGER NOT NULL,
    line_total INTEGER GENERATED ALWAYS AS (unit_price * quantity) STORED
);

-- 생성 열(line_total)은 INSERT 목록에서 뺀다
INSERT INTO order_items (item_id, product, unit_price, quantity) VALUES
    (1, '키보드', 45000, 2),
    (2, '마우스', 18000, 3),
    (3, '모니터', 210000, 1),
    (4, '케이블', 5000, 4);

-- 1) 계산된 값 조회
SELECT item_id, product, unit_price, quantity, line_total
FROM order_items
ORDER BY item_id;

-- 2) 원본을 바꾸면 생성 열도 자동으로 바뀐다
UPDATE order_items SET quantity = 5 WHERE item_id = 2;

SELECT product, quantity, line_total
FROM order_items
WHERE item_id = 2;

-- 3) 집계와 조건에도 일반 열처럼 쓴다
SELECT COUNT(*) AS big_items, SUM(line_total) AS big_total
FROM order_items
WHERE line_total >= 90000;

-- 4) 이미 있는 테이블에 VIRTUAL 생성 열 추가 (SQLite 는 ALTER TABLE 로 STORED 열은 추가할 수 없다)
ALTER TABLE order_items
    ADD COLUMN price_grade VARCHAR(10)
    GENERATED ALWAYS AS (
        CASE WHEN unit_price >= 100000 THEN '고가'
             WHEN unit_price >= 20000 THEN '중가'
             ELSE '저가'
        END
    ) VIRTUAL;

SELECT product, unit_price, price_grade
FROM order_items
ORDER BY unit_price DESC;

-- 5) 생성 열에 인덱스: 계산 결과로 검색하거나 정렬할 때 도움이 된다
CREATE INDEX idx_order_items_total ON order_items (line_total);

SELECT product, line_total
FROM order_items
WHERE line_total >= 90000
ORDER BY line_total DESC;

-- 6) 생성 열에는 직접 값을 넣을 수 없다 (주석을 풀면 오류)
-- UPDATE order_items SET line_total = 0 WHERE item_id = 1;

-- 연습 문제
--   1) line_total 의 10%를 반올림한 값을 보여 주는 VIRTUAL 생성 열 vat 를 추가하고 조회해 보세요.
--   2) quantity 가 3 이상이면 '묶음', 아니면 '낱개'인 생성 열을 추가하고, 그 열로 GROUP BY 해서 line_total 합계를 구해 보세요.
