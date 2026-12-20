-- Day 68: 데이터가 바뀌면 자동으로 실행하기 (트리거, TRIGGER)
-- 목표: INSERT·UPDATE·DELETE 가 일어날 때 자동으로 실행되는 트리거로 변경 이력과 재고를 자동 관리하는 방법을 익힌다.

-- 개념 설명
--   트리거: 특정 테이블에 INSERT / UPDATE / DELETE 가 일어날 때 DB 가 자동으로 실행하는 SQL 묶음이다.
--   형식: CREATE TRIGGER 이름 {BEFORE|AFTER} {INSERT|UPDATE|DELETE} ON 테이블 FOR EACH ROW BEGIN ... END;
--   트리거 안에서는 바뀌는 행을 NEW(새 값), OLD(옛 값)로 참조한다.
--     - INSERT: NEW 만 있음 / DELETE: OLD 만 있음 / UPDATE: 둘 다 있음
--   대표 용도: 변경 이력(감사 로그) 기록, 재고·잔액 자동 반영, 잘못된 값 차단
--   주의: 눈에 보이지 않는 동작이라 남용하면 원인 추적이 어렵다. 꼭 필요한 곳에만 쓴다.
--   방언 차이: SQLite 는 아래 형식 그대로 실행된다.
--     MySQL 은 BEGIN~END 안의 세미콜론 때문에 DELIMITER // ... END // DELIMITER ; 로 감싸 실행한다.
--     (SQLite 의 SELECT RAISE(ABORT, '메시지') 는 MySQL 에서 SIGNAL SQLSTATE '45000' 으로 대체한다.)

DROP TRIGGER IF EXISTS trg_order_insert;
DROP TRIGGER IF EXISTS trg_price_update;
DROP TRIGGER IF EXISTS trg_stock_check;
DROP TABLE IF EXISTS price_log;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;

CREATE TABLE products (
    id    INTEGER PRIMARY KEY,
    name  VARCHAR(20) NOT NULL,
    price INTEGER NOT NULL,
    stock INTEGER NOT NULL
);

CREATE TABLE orders (
    id         INTEGER PRIMARY KEY,
    product_id INTEGER NOT NULL,
    qty        INTEGER NOT NULL
);

CREATE TABLE price_log (
    id         INTEGER PRIMARY KEY,
    product_id INTEGER NOT NULL,
    old_price  INTEGER,
    new_price  INTEGER
);

INSERT INTO products (id, name, price, stock) VALUES
    (1, '노트', 2000, 10),
    (2, '볼펜', 1000, 5);

-- 1) 주문이 들어오면 재고를 자동으로 줄이는 트리거
CREATE TRIGGER trg_order_insert
AFTER INSERT ON orders
FOR EACH ROW
BEGIN
    UPDATE products SET stock = stock - NEW.qty WHERE id = NEW.product_id;
END;

INSERT INTO orders (product_id, qty) VALUES (1, 3);
INSERT INTO orders (product_id, qty) VALUES (2, 2);
SELECT id, name, stock FROM products ORDER BY id;
-- 결과: 1 노트 7, 2 볼펜 3 (주문만 넣었는데 재고가 자동으로 줄었다)

-- 2) 가격이 바뀌면 옛 값과 새 값을 이력 테이블에 남기는 트리거
--    WHEN 조건으로 가격이 실제로 달라질 때만 실행한다.
CREATE TRIGGER trg_price_update
AFTER UPDATE OF price ON products
FOR EACH ROW
WHEN OLD.price <> NEW.price
BEGIN
    INSERT INTO price_log (product_id, old_price, new_price)
    VALUES (OLD.id, OLD.price, NEW.price);
END;

UPDATE products SET price = 2500 WHERE id = 1;
UPDATE products SET price = 1000 WHERE id = 2;   -- 값이 같으므로 기록되지 않는다
SELECT product_id, old_price, new_price FROM price_log;
-- 결과: 1 2000 2500 (한 건만 기록됨)

-- 3) 재고보다 많이 주문하면 막는 트리거 (BEFORE 로 사전 검사)
CREATE TRIGGER trg_stock_check
BEFORE INSERT ON orders
FOR EACH ROW
WHEN NEW.qty > (SELECT stock FROM products WHERE id = NEW.product_id)
BEGIN
    SELECT RAISE(ABORT, '재고가 부족합니다');
END;

-- 아래 문장은 오류로 거절된다. (재고 3 인 볼펜을 100개 주문)
-- INSERT INTO orders (product_id, qty) VALUES (2, 100);

-- 4) 정상 주문은 통과하고 재고가 반영된다
INSERT INTO orders (product_id, qty) VALUES (2, 3);
SELECT name, stock FROM products WHERE id = 2;
-- 결과: 볼펜 0

-- 5) 주문 수와 이력 건수 확인
SELECT
    (SELECT COUNT(*) FROM orders)    AS order_cnt,
    (SELECT COUNT(*) FROM price_log) AS log_cnt;
-- 결과: order_cnt 3, log_cnt 1

-- 6) 트리거 삭제
DROP TRIGGER IF EXISTS trg_stock_check;

-- 연습 문제
-- 1) products 에서 행이 삭제되면 삭제된 상품의 id 와 이름을 보관하는 deleted_products 테이블에 자동으로 넣는 AFTER DELETE 트리거를 만들어 보세요.
-- 2) 주문 취소(DELETE FROM orders)가 일어나면 재고를 qty 만큼 다시 늘려 주는 AFTER DELETE 트리거를 만들어 보세요.
