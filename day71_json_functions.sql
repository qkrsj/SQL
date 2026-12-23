-- Day 71: JSON 데이터 다루기 (json_extract, json_each, json_group_array, json_set)
-- 목표: 주문 한 건에 상품 목록이 JSON 으로 들어 있는 테이블에서 값을 꺼내고, 배열을 행으로 펼쳐 집계하고, JSON 을 수정·인덱싱한다.

-- 개념 설명
--   json_extract(json, '$.키')   : JSON 에서 값을 꺼낸다. 경로는 $.키, $.배열[0], $.객체.키 형태.
--                                  없는 키는 NULL, JSON null 도 SQL NULL 로 나온다. (구분은 json_type 으로)
--   json_array_length(json, 경로): 배열 길이.
--   json_each(json, 경로)        : 배열/객체를 행으로 펼치는 테이블 함수. key, value 열을 가진다.
--                                  FROM orders o, json_each(o.payload, '$.items') j  ← 행마다 펼쳐 조인(LATERAL 효과)
--   json_group_array / json_group_object : 여러 행을 JSON 배열/객체로 묶는 집계 함수.
--   json_set / json_remove       : JSON 의 일부를 바꾸거나 지운 새 JSON 을 돌려준다. (UPDATE 와 함께 사용)
--   json_valid                   : CHECK 제약으로 잘못된 JSON 저장을 막는다.
--   [방언 차이] SQLite 3.38+ 는 -> , ->> 연산자도 쓸 수 있고, 아래 예제는 json_extract 로 통일했다.
--     MySQL      : JSON 타입, JSON_EXTRACT(), ->> 연산자, 배열 펼치기는 JSON_TABLE(payload, '$.items[*]' COLUMNS (...))
--     PostgreSQL : jsonb 타입, ->> 연산자, jsonb_array_elements()
--     즉 json_each 부분은 DB 마다 문법이 크게 다르다. 개념(펼치기 → 집계)은 같다.
--   실무 주의: 자주 조회·조인하는 값은 JSON 안에 숨기지 말고 일반 열로 빼는 편이 낫다. (생성 열 + 인덱스로 절충 가능)

DROP TABLE IF EXISTS orders_json;

CREATE TABLE orders_json (
    id      INTEGER PRIMARY KEY,
    payload TEXT NOT NULL CHECK (json_valid(payload))
);

INSERT INTO orders_json (id, payload) VALUES
(1, '{"customer":"kim","city":"Seoul","items":[{"sku":"A1","qty":2,"price":1000},{"sku":"B2","qty":1,"price":5000}],"coupon":"NEW10"}'),
(2, '{"customer":"lee","city":"Busan","items":[{"sku":"A1","qty":5,"price":1000}]}'),
(3, '{"customer":"park","city":"Seoul","items":[{"sku":"C3","qty":3,"price":2000},{"sku":"B2","qty":2,"price":5000},{"sku":"A1","qty":1,"price":1000}],"coupon":null}'),
(4, '{"customer":"choi","city":"Daegu","items":[]}');

-- 1) 값 꺼내기: 없는 키(coupon)는 NULL
SELECT id,
       json_extract(payload, '$.customer') AS customer,
       json_extract(payload, '$.city')     AS city,
       json_extract(payload, '$.coupon')   AS coupon
FROM orders_json
ORDER BY id;
-- 결과: (1, kim,  Seoul, NEW10)
--       (2, lee,  Busan, NULL)
--       (3, park, Seoul, NULL)
--       (4, choi, Daegu, NULL)

-- 2) 배열 길이와 첫 번째 원소
SELECT id,
       json_array_length(payload, '$.items')  AS n_items,
       json_extract(payload, '$.items[0].sku') AS first_sku
FROM orders_json
ORDER BY id;
-- 결과: (1, 2, A1)
--       (2, 1, A1)
--       (3, 3, C3)
--       (4, 0, NULL)

-- 3) 키가 없는 것과 JSON null 은 json_type 으로 구분된다. 둘 다 COALESCE 로 기본값 처리 가능.
SELECT id,
       COALESCE(json_extract(payload, '$.coupon'), '(없음)') AS coupon,
       json_type(payload, '$.coupon')                        AS coupon_type
FROM orders_json
ORDER BY id;
-- 결과: (1, NEW10,  text)
--       (2, (없음), NULL)   ← 키 자체가 없음
--       (3, (없음), null)   ← 키는 있고 값이 JSON null
--       (4, (없음), NULL)

-- 4) 배열을 행으로 펼치기: 주문 1건 → 상품 줄 N개
SELECT o.id,
       json_extract(j.value, '$.sku') AS sku,
       json_extract(j.value, '$.qty') AS qty,
       json_extract(j.value, '$.qty') * json_extract(j.value, '$.price') AS line_amt
FROM orders_json o, json_each(o.payload, '$.items') AS j
ORDER BY o.id, j.key;
-- 결과: (1, A1, 2, 2000)
--       (1, B2, 1, 5000)
--       (2, A1, 5, 5000)
--       (3, C3, 3, 6000)
--       (3, B2, 2, 10000)
--       (3, A1, 1, 1000)
--       (주문 4는 빈 배열이라 행이 없다.)

-- 5) 주문별 합계: 빈 배열 주문(4)도 남기려면 LEFT JOIN + COALESCE
SELECT o.id,
       json_extract(o.payload, '$.customer') AS customer,
       COALESCE(SUM(json_extract(j.value, '$.qty') * json_extract(j.value, '$.price')), 0) AS total
FROM orders_json o
LEFT JOIN json_each(o.payload, '$.items') j
GROUP BY o.id
ORDER BY o.id;
-- 결과: (1, kim, 7000)
--       (2, lee, 5000)
--       (3, park, 17000)
--       (4, choi, 0)

-- 6) 상품(sku)별 판매 수량과 주문 수 (펼친 뒤 GROUP BY)
SELECT json_extract(j.value, '$.sku') AS sku,
       SUM(json_extract(j.value, '$.qty')) AS qty,
       COUNT(DISTINCT o.id)                AS orders
FROM orders_json o, json_each(o.payload, '$.items') j
GROUP BY sku
ORDER BY qty DESC, sku;
-- 결과: (A1, 8, 3)
--       (B2, 3, 2)
--       (C3, 3, 1)

-- 7) 특정 상품(B2)을 포함한 주문 찾기: EXISTS + json_each (JOIN 으로 하면 주문이 중복될 수 있다)
SELECT id
FROM orders_json o
WHERE EXISTS (
    SELECT 1 FROM json_each(o.payload, '$.items') j
    WHERE json_extract(j.value, '$.sku') = 'B2'
)
ORDER BY id;
-- 결과: 1, 3

-- 8) 행 → JSON 묶기: 도시별 고객 배열, 고객별 상품 종류 수 객체
SELECT json_extract(payload, '$.city') AS city,
       json_group_array(json_extract(payload, '$.customer')) AS customers
FROM orders_json
GROUP BY city
ORDER BY city;
-- 결과: (Busan, ["lee"])
--       (Daegu, ["choi"])
--       (Seoul, ["kim","park"])   ← 배열 안의 순서는 보장되지 않는다. 필요하면 정렬된 서브쿼리에서 묶는다.

SELECT json_extract(payload, '$.city') AS city,
       json_group_object(json_extract(payload, '$.customer'), json_array_length(payload, '$.items')) AS kinds
FROM orders_json
GROUP BY city
ORDER BY city;
-- 결과: (Busan, {"lee":1})
--       (Daegu, {"choi":0})
--       (Seoul, {"kim":2,"park":3})

-- 9) JSON 수정: 키 추가·변경(json_set), 키 삭제(json_remove)
UPDATE orders_json SET payload = json_set(payload, '$.coupon', 'VIP20', '$.status', 'PAID') WHERE id = 2;
UPDATE orders_json SET payload = json_remove(payload, '$.coupon') WHERE id = 1;
SELECT id, payload FROM orders_json WHERE id IN (1, 2) ORDER BY id;
-- 결과: (1, {"customer":"kim","city":"Seoul","items":[{"sku":"A1","qty":2,"price":1000},{"sku":"B2","qty":1,"price":5000}]})
--       (2, {"customer":"lee","city":"Busan","items":[{"sku":"A1","qty":5,"price":1000}],"coupon":"VIP20","status":"PAID"})

-- 10) 생성 열 + 인덱스로 JSON 안의 값을 빠르게 검색
--     (SQLite 는 ALTER TABLE 로 VIRTUAL 생성 열을 추가할 수 있다. MySQL 은 GENERATED ALWAYS AS (...) VIRTUAL 로 동일하게 가능.)
ALTER TABLE orders_json ADD COLUMN city TEXT GENERATED ALWAYS AS (json_extract(payload, '$.city')) VIRTUAL;
CREATE INDEX idx_oj_city ON orders_json (city);
EXPLAIN QUERY PLAN SELECT id FROM orders_json WHERE city = 'Seoul';
-- 결과: SEARCH orders_json USING INDEX idx_oj_city (city=?)
SELECT id FROM orders_json WHERE city = 'Seoul' ORDER BY id;
-- 결과: 1, 3

-- 연습 문제
-- 1) 주문 합계(수량 × 단가의 합)가 6000 초과인 주문의 id, 고객명, 합계를 구하세요. (힌트: 5번 쿼리 + HAVING)
-- 2) 상품(sku)별 매출액(수량 × 단가의 합)을 큰 순서로 구하고, 전체 매출에서 차지하는 비중(%)도 소수 첫째 자리까지
--    함께 보여 주세요. (힌트: 펼친 결과를 CTE 로 만들고 SUM() OVER () 사용)

-- 정답 예시
-- 1) SELECT o.id, json_extract(o.payload, '$.customer') AS customer,
--           SUM(json_extract(j.value, '$.qty') * json_extract(j.value, '$.price')) AS total
--    FROM orders_json o, json_each(o.payload, '$.items') j
--    GROUP BY o.id
--    HAVING total > 6000
--    ORDER BY o.id;
--    결과: (1, kim, 7000), (3, park, 17000)
--    (9번에서 coupon 을 지웠을 뿐 items 는 그대로이므로 합계는 변하지 않는다.)
-- 2) WITH lines AS (
--        SELECT json_extract(j.value, '$.sku') AS sku,
--               json_extract(j.value, '$.qty') * json_extract(j.value, '$.price') AS amt
--        FROM orders_json o, json_each(o.payload, '$.items') j
--    )
--    SELECT sku, SUM(amt) AS revenue,
--           ROUND(100.0 * SUM(amt) / SUM(SUM(amt)) OVER (), 1) AS pct
--    FROM lines
--    GROUP BY sku
--    ORDER BY revenue DESC;
--    결과: (B2, 15000, 51.7), (A1, 8000, 27.6), (C3, 6000, 20.7)   ← 합계 29000
