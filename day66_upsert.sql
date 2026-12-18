-- Day 66: 있으면 수정, 없으면 추가 (UPSERT)
-- 목표: 같은 키가 이미 있을 때 오류 없이 무시하거나 값을 갱신하는 방법을 익힌다.

-- 개념 설명
--   PRIMARY KEY 나 UNIQUE 가 걸린 열에 이미 있는 값을 INSERT 하면 오류가 난다.
--   UPSERT = UPDATE + INSERT. "없으면 추가, 있으면 수정"을 한 문장으로 처리한다.
--   (SQLite)  INSERT ... ON CONFLICT (키) DO UPDATE SET 열 = excluded.열
--             INSERT ... ON CONFLICT (키) DO NOTHING        -- 충돌하면 무시
--             excluded 는 "새로 넣으려던 값"을 가리키는 특별한 이름이다.
--   (MySQL)   INSERT ... ON DUPLICATE KEY UPDATE 열 = VALUES(열)
--             INSERT IGNORE INTO ...                         -- 충돌하면 무시
--   아래 예제는 SQLite 문법이다. 충돌 판단 기준이 되는 키에는 반드시 PRIMARY KEY/UNIQUE가 있어야 한다.

DROP TABLE IF EXISTS inventory;

CREATE TABLE inventory (
    product_code VARCHAR(10) PRIMARY KEY,
    name         VARCHAR(30) NOT NULL,
    stock        INTEGER NOT NULL
);

INSERT INTO inventory (product_code, name, stock) VALUES
    ('A001', '볼펜', 100),
    ('A002', '노트', 50),
    ('A003', '지우개', 30);

-- 1) 그냥 INSERT: 이미 있는 키라 오류 발생 (주석 해제하면 확인 가능)
-- INSERT INTO inventory (product_code, name, stock) VALUES ('A001', '볼펜', 10);

-- 2) DO NOTHING: 이미 있으면 건너뛰고, 없는 것만 추가
INSERT INTO inventory (product_code, name, stock) VALUES
    ('A001', '볼펜', 999),
    ('A004', '형광펜', 20)
ON CONFLICT (product_code) DO NOTHING;

SELECT * FROM inventory ORDER BY product_code;
-- 결과: A001 은 100 그대로, A004 만 새로 추가된다.

-- 3) DO UPDATE: 이미 있으면 값을 갱신 (재고를 새 값으로 덮어쓰기)
INSERT INTO inventory (product_code, name, stock) VALUES
    ('A002', '노트', 80),
    ('A005', '스테이플러', 15)
ON CONFLICT (product_code) DO UPDATE SET stock = excluded.stock;

SELECT * FROM inventory ORDER BY product_code;
-- 결과: A002 재고는 80 으로 바뀌고, A005 가 새로 추가된다.

-- 4) DO UPDATE: 기존 값에 더하기 (입고 처리)
INSERT INTO inventory (product_code, name, stock) VALUES
    ('A001', '볼펜', 40),
    ('A006', '가위', 10)
ON CONFLICT (product_code) DO UPDATE SET stock = inventory.stock + excluded.stock;

SELECT * FROM inventory ORDER BY product_code;
-- 결과: A001 은 100 + 40 = 140, A006 이 새로 추가된다.

-- 5) 방문 횟수 세기: 처음이면 1, 이후에는 +1
DROP TABLE IF EXISTS page_views;
CREATE TABLE page_views (
    page  VARCHAR(20) PRIMARY KEY,
    views INTEGER NOT NULL
);

INSERT INTO page_views (page, views) VALUES ('home', 1)
ON CONFLICT (page) DO UPDATE SET views = page_views.views + 1;
INSERT INTO page_views (page, views) VALUES ('home', 1)
ON CONFLICT (page) DO UPDATE SET views = page_views.views + 1;
INSERT INTO page_views (page, views) VALUES ('about', 1)
ON CONFLICT (page) DO UPDATE SET views = page_views.views + 1;

SELECT * FROM page_views ORDER BY page;
-- 결과: home 2, about 1

-- 연습 문제
-- 1) inventory 에 ('A003', '지우개', 5) 와 ('A007', '자', 25) 를 넣되,
--    이미 있는 A003 은 재고를 5 만큼 더하고 A007 은 새로 추가하는 UPSERT 를 작성해 보세요.
-- 2) page_views 에 'contact' 페이지 방문을 3번 기록한 뒤, 조회수가 2 이상인 페이지만 조회해 보세요.
