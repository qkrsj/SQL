-- Day 73: 동시 수정 충돌 막기 (갱신 손실, 낙관적 락 version 컬럼, 조건부 원자적 UPDATE, 재고 초과 판매 방지)
-- 목표: 두 사용자가 같은 행을 동시에 고칠 때 생기는 "갱신 손실(lost update)"을 재현하고,
--       version 컬럼을 이용한 낙관적 락과 조건부 UPDATE 로 안전하게 막는 패턴을 익힌다.

-- 개념 설명
--   갱신 손실(lost update): 두 세션이 같은 값을 읽고(SELECT) 각자 계산해서 덮어쓰면(UPDATE ... SET stock = 계산값)
--     먼저 쓴 쪽의 변경이 사라진다. "읽기 → 애플리케이션 계산 → 쓰기" 3단계가 문제의 원인이다.
--   해결 1) 원자적 상대 갱신: SET stock = stock - 3 처럼 DB 가 현재 값을 기준으로 계산하게 한다.
--           여기에 WHERE stock >= 3 조건을 붙이면 "검사 + 차감"이 한 문장으로 끝나서 재고가 음수가 되지 않는다.
--   해결 2) 낙관적 락(optimistic lock): 행에 version 컬럼을 두고,
--           UPDATE ... SET ..., version = version + 1 WHERE id = ? AND version = (읽었을 때의 version)
--           으로 쓴다. 그 사이 누가 바꿨다면 version 이 달라 0행이 갱신되고, 앱은 영향 행 수로 충돌을 감지해 재시도한다.
--           (충돌이 드물 때 유리. 충돌이 잦으면 비관적 락이 낫다.)
--   해결 3) 비관적 락(pessimistic lock): 읽을 때부터 잠근다.
--           MySQL/PostgreSQL: SELECT ... FOR UPDATE (트랜잭션 안에서) / SQLite: 행 잠금이 없어서
--           BEGIN IMMEDIATE 로 쓰기 잠금을 먼저 잡는다(DB 전체 단위).
--   영향 행 수 확인: SQLite SELECT changes() / MySQL ROW_COUNT() (앱에서는 드라이버의 affected rows).
--   [방언 차이] RETURNING 은 SQLite 3.35+ / PostgreSQL 에서만 되고 MySQL 에는 없다.
--     이 파일은 같은 연결 안에서 "세션 A, 세션 B"가 번갈아 실행되는 순서를 SQL 로 흉내 낸 것이다.
--     실제 동시 실행은 연결 두 개가 필요하지만, 결과를 결정하는 것은 "실행 순서"이므로 같은 결론을 얻는다.

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;

CREATE TABLE products (
    id      INTEGER PRIMARY KEY,
    name    TEXT NOT NULL,
    stock   INTEGER NOT NULL CHECK (stock >= 0),
    version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE orders (
    id         INTEGER PRIMARY KEY,
    product_id INTEGER NOT NULL REFERENCES products(id),
    qty        INTEGER NOT NULL,
    buyer      TEXT NOT NULL
);

INSERT INTO products (id, name, stock) VALUES
(1, '키보드', 5),
(2, '마우스', 5),
(3, '모니터', 5);

-- 1) 갱신 손실 재현 (상품 1): 둘 다 재고 5 를 읽고, A 는 3개, B 는 2개를 판다고 계산한다.
--    세션 A: SELECT stock FROM products WHERE id = 1;   → 5
--    세션 B: SELECT stock FROM products WHERE id = 1;   → 5
UPDATE products SET stock = 5 - 3 WHERE id = 1;   -- 세션 A 가 (읽은 값 5) - 3 = 2 를 기록
UPDATE products SET stock = 5 - 2 WHERE id = 1;   -- 세션 B 가 (읽은 값 5) - 2 = 3 을 기록, A 의 차감이 사라짐
SELECT id, name, stock FROM products WHERE id = 1;
-- 결과: (1, 키보드, 3)   ← 5개에서 5개를 팔았으니 0 이어야 하는데 3 이 남았다 (3개 분량 손실)

-- 2) 원자적 상대 갱신 (상품 2): 값을 읽어 계산하지 않고 DB 가 현재 값에서 빼게 한다.
UPDATE products SET stock = stock - 3 WHERE id = 2;   -- 세션 A
UPDATE products SET stock = stock - 2 WHERE id = 2;   -- 세션 B
SELECT id, name, stock FROM products WHERE id = 2;
-- 결과: (2, 마우스, 0)   ← 두 차감이 모두 반영됨

-- 3) 재고 초과 판매 방지: "검사 + 차감"을 한 문장으로 (상품 3, 재고 5)
UPDATE products SET stock = stock - 4 WHERE id = 3 AND stock >= 4;   -- 세션 A
SELECT changes() AS affected_a;
-- 결과: 1   ← 성공 (재고 5 → 1)
UPDATE products SET stock = stock - 3 WHERE id = 3 AND stock >= 3;   -- 세션 B
SELECT changes() AS affected_b;
-- 결과: 0   ← 재고 1 < 3 이라 0행 갱신. 앱은 "재고 부족"으로 처리한다.
SELECT id, name, stock FROM products WHERE id = 3;
-- 결과: (3, 모니터, 1)   ← CHECK (stock >= 0) 만으로는 오류가 나지만, 조건부 UPDATE 는 오류 없이 0행으로 알려 준다.

-- 4) 낙관적 락: 값 설정형 수정에서도 충돌을 감지한다. 상품 1 을 다시 입고 처리한다.
--    두 관리자가 같은 행(version = 1)을 읽고 각자 재고를 직접 입력한다.
SELECT id, stock, version FROM products WHERE id = 1;
-- 결과: (1, 3, 1)   ← 두 관리자가 읽은 상태
UPDATE products SET stock = 10, version = version + 1 WHERE id = 1 AND version = 1;   -- 관리자 A
SELECT changes() AS affected_a;
-- 결과: 1   ← 성공, version 은 2 로 올라감
UPDATE products SET stock = 7, version = version + 1 WHERE id = 1 AND version = 1;    -- 관리자 B (옛 version 으로 시도)
SELECT changes() AS affected_b;
-- 결과: 0   ← 충돌 감지. B 는 최신 행을 다시 읽고 판단한 뒤 재시도해야 한다.
SELECT id, stock, version FROM products WHERE id = 1;
-- 결과: (1, 10, 2)   ← A 의 변경이 보존됨

-- 5) 재시도: B 가 최신 version(2)을 읽고 다시 시도 (여기서는 현재 재고에 +5 입고라는 상대 갱신으로)
UPDATE products SET stock = stock + 5, version = version + 1 WHERE id = 1 AND version = 2;
SELECT changes() AS affected_b_retry;
-- 결과: 1
SELECT id, stock, version FROM products WHERE id = 1;
-- 결과: (1, 15, 3)

-- 6) 주문 INSERT 와 재고 확인을 한 문장으로: 재고가 충분할 때만 주문 행이 만들어진다 (상품 2 는 재고 0)
--    INSERT ... SELECT 의 WHERE 에서 재고를 확인하므로 조건을 만족하지 않으면 0행이 삽입된다.
INSERT INTO orders (product_id, qty, buyer)
SELECT id, 1, 'kim' FROM products WHERE id = 2 AND stock >= 1;
SELECT changes() AS inserted_kim;
-- 결과: 0   ← 마우스 재고 0 이므로 주문 불가
INSERT INTO orders (product_id, qty, buyer)
SELECT id, 2, 'lee' FROM products WHERE id = 1 AND stock >= 2;
SELECT changes() AS inserted_lee;
-- 결과: 1
-- 주의: 위 INSERT 는 주문만 만들 뿐 재고는 줄이지 않는다. 실무에서는 같은 트랜잭션 안에서
--       조건부 UPDATE(영향 행 1 확인) → INSERT 순서로 묶고, UPDATE 가 0행이면 ROLLBACK 한다.
BEGIN;
UPDATE products SET stock = stock - 2, version = version + 1 WHERE id = 1 AND stock >= 2;
COMMIT;
SELECT p.name, p.stock, p.version, (SELECT COUNT(*) FROM orders o WHERE o.product_id = p.id) AS order_cnt
FROM products p
ORDER BY p.id;
-- 결과: (키보드, 13, 4, 1)
--       (마우스, 0, 1, 0)
--       (모니터, 1, 1, 0)
--   ※ 상품 2,3 의 version 은 1 그대로다: 2~3번 예제의 UPDATE 는 version 을 올리지 않았기 때문이다.
--     낙관적 락을 쓰기로 했다면 "모든 갱신 경로"가 version 을 올려야 한다는 점이 실무의 함정이다.

-- 연습 문제
-- 1) 마우스(id 2)에 낙관적 락 규칙을 지켜 +8 입고를 하되, 읽은 version(1) 기준으로 WHERE 에 version 조건을 넣어 작성하고
--    changes() 로 성공 여부를 확인하시오. 그 직후 같은 version(1)으로 +3 입고를 다시 시도하면 몇 행이 갱신되는지 쓰시오.
-- 2) 모니터(id 3, 재고 1)에 대해 "수량 q 를 주문하면 재고가 충분할 때만 차감하고 orders 에도 기록"하는 두 문장을
--    트랜잭션으로 묶어 쓰시오. q = 2 일 때 어느 시점에 실패를 알 수 있고, 그때 앱이 해야 할 일은 무엇인가?
