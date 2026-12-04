-- Day 52: 재고 흐름 계산 (누적 잔액)
-- 목표: 입고·출고 기록만 저장된 표에서 시점별 재고(잔액)를 계산하고, 재고가 부족해지는 순간을 찾는다.

-- 개념 설명
--   이력(ledger) 테이블: '현재 재고' 대신 들어오고 나간 기록을 한 줄씩 쌓는 방식. 통장 거래 내역과 같다.
--   부호 붙이기: 입고(IN)는 +qty, 출고(OUT)는 -qty 로 바꾼 뒤 더하면 재고가 된다. (CASE WHEN)
--   누적합: SUM(...) OVER (PARTITION BY 상품 ORDER BY 날짜, id)
--           PARTITION BY 는 상품마다 따로 계산하고, ORDER BY 는 더하는 순서를 정한다.
--   같은 날짜에 기록이 여러 건일 수 있으므로 ORDER BY 에 id 를 함께 써서 순서를 하나로 정한다.
--   현재 재고만 필요하면 윈도우 함수 없이 GROUP BY + SUM 으로 충분하다.

DROP TABLE IF EXISTS stock_moves;

CREATE TABLE stock_moves (
    id        INTEGER PRIMARY KEY,
    product   VARCHAR(20) NOT NULL,
    moved_at  DATE        NOT NULL,
    move_type VARCHAR(3)  NOT NULL CHECK (move_type IN ('IN', 'OUT')),
    qty       INTEGER     NOT NULL CHECK (qty > 0)
);

INSERT INTO stock_moves (id, product, moved_at, move_type, qty) VALUES
    (1, '노트북', '2026-03-01', 'IN',  10),
    (2, '노트북', '2026-03-03', 'OUT',  4),
    (3, '노트북', '2026-03-05', 'OUT',  5),
    (4, '노트북', '2026-03-08', 'IN',   8),
    (5, '마우스', '2026-03-01', 'IN',  30),
    (6, '마우스', '2026-03-02', 'OUT', 12),
    (7, '마우스', '2026-03-02', 'OUT', 15),
    (8, '마우스', '2026-03-06', 'IN',  20),
    (9, '마우스', '2026-03-09', 'OUT',  7);

-- 1) 입고는 +, 출고는 - 로 부호 붙이기
SELECT id, product, moved_at, move_type, qty,
       CASE WHEN move_type = 'IN' THEN qty ELSE -qty END AS signed_qty
FROM stock_moves
ORDER BY product, moved_at, id;

-- 2) 상품별 현재 재고
SELECT product,
       SUM(CASE WHEN move_type = 'IN' THEN qty ELSE -qty END) AS current_stock
FROM stock_moves
GROUP BY product
ORDER BY product;

-- 3) 기록이 생길 때마다의 재고 (누적 잔액)
SELECT product, moved_at, move_type, qty,
       SUM(CASE WHEN move_type = 'IN' THEN qty ELSE -qty END)
           OVER (PARTITION BY product ORDER BY moved_at, id) AS balance
FROM stock_moves
ORDER BY product, moved_at, id;

-- 4) 재고가 5개 이하로 떨어진 순간 찾기
--    윈도우 함수 결과는 WHERE 에서 바로 쓸 수 없으므로 CTE 로 한 번 감싼다.
WITH history AS (
    SELECT id, product, moved_at,
           SUM(CASE WHEN move_type = 'IN' THEN qty ELSE -qty END)
               OVER (PARTITION BY product ORDER BY moved_at, id) AS balance
    FROM stock_moves
)
SELECT product, moved_at, balance
FROM history
WHERE balance <= 5
ORDER BY product, moved_at, id;

-- 5) 상품별 최저 재고와 최고 재고
WITH history AS (
    SELECT product,
           SUM(CASE WHEN move_type = 'IN' THEN qty ELSE -qty END)
               OVER (PARTITION BY product ORDER BY moved_at, id) AS balance
    FROM stock_moves
)
SELECT product,
       MIN(balance) AS min_balance,
       MAX(balance) AS max_balance
FROM history
GROUP BY product
ORDER BY product;

-- 연습 문제
-- 문제 1) 상품별 총 입고 수량과 총 출고 수량을 한 행에 나란히 구해 보세요.
--        (힌트: SUM(CASE WHEN move_type = 'IN' THEN qty ELSE 0 END))
-- 문제 2) 3월 5일까지의 기록만 반영한 상품별 재고를 구해 보세요.
--        (힌트: WHERE moved_at <= '2026-03-05' 를 GROUP BY 앞에 둡니다)
