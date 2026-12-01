-- Day 49: 이상치 탐지 (평균·표준편차, IQR)
-- 목표: 다른 값들과 크게 동떨어진 값(이상치)을 SQL로 찾아내는 두 가지 방법을 익힌다.

-- 개념 설명
--   이상치: 대부분의 값과 너무 다른 값. 입력 오류, 이벤트성 대량 주문, 부정 거래 등을 찾을 때 쓴다.
--   방법 1) 평균 ± k * 표준편차 밖에 있는 값을 이상치로 본다. (보통 k = 2 또는 3)
--           분산 = AVG(x*x) - AVG(x)*AVG(x)  (표준편차 = 분산의 제곱근)
--           SQRT 함수는 SQLite 버전에 따라 없을 수 있으므로,
--           |x - 평균| > k * 표준편차  대신  (x - 평균)^2 > k^2 * 분산  으로 비교하면 어디서든 동작한다.
--   방법 2) IQR(사분위 범위): Q1(하위 25%), Q3(상위 25%) 위치의 값을 구해 IQR = Q3 - Q1 으로 한다.
--           Q1 - 1.5*IQR 보다 작거나 Q3 + 1.5*IQR 보다 크면 이상치. 극단값에 덜 흔들려서 더 튼튼하다.
--           사분위 값은 ROW_NUMBER 로 순위를 매긴 뒤 해당 순위의 값을 고르는 방식으로 구한다.
--   주의: 평균과 표준편차는 이상치 자체에 영향을 받는다. 극단값이 크면 기준이 너무 넓어져 놓치기도 한다.

DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    order_id INTEGER PRIMARY KEY,
    customer TEXT    NOT NULL,
    amount   INTEGER NOT NULL
);

INSERT INTO orders (order_id, customer, amount) VALUES
    (1,  '김민수', 32000),
    (2,  '이서연', 28000),
    (3,  '박지훈', 35000),
    (4,  '최유나', 30000),
    (5,  '정하늘', 27000),
    (6,  '강도윤', 33000),
    (7,  '윤서아', 29000),
    (8,  '임준호', 31000),
    (9,  '한지우', 34000),
    (10, '오세진', 26000),
    (11, '서예린', 36000),
    (12, '문태양', 480000),  -- 이상하게 큰 주문
    (13, '배수아', 500);     -- 이상하게 작은 주문

-- 1) 전체 통계: 평균, 분산, 최솟값, 최댓값
SELECT COUNT(*)                                   AS cnt,
       ROUND(AVG(amount), 1)                      AS avg_amount,
       ROUND(AVG(1.0 * amount * amount) - AVG(amount) * AVG(amount), 1) AS variance,
       MIN(amount)                                AS min_amount,
       MAX(amount)                                AS max_amount
FROM orders;

-- 2) 평균 ± 2 표준편차 밖의 주문 찾기 (제곱 비교로 SQRT 없이)
WITH stats AS (
    SELECT AVG(amount) AS avg_amt,
           AVG(1.0 * amount * amount) - AVG(amount) * AVG(amount) AS var_amt
    FROM orders
)
SELECT o.order_id, o.customer, o.amount,
       ROUND(s.avg_amt, 0) AS avg_amount
FROM orders o
CROSS JOIN stats s
WHERE (o.amount - s.avg_amt) * (o.amount - s.avg_amt) > 4 * s.var_amt   -- 2^2 = 4
ORDER BY o.amount DESC;

-- (2번 결과 참고: 480000 하나가 평균·분산을 크게 키워서, 500원짜리 작은 이상치는 잡히지 않는다.)

-- 3) IQR 방법: 순위로 Q1, Q3 값 구하기 (간단히 25%, 75% 위치의 순위 값 사용)
WITH ranked AS (
    SELECT amount,
           ROW_NUMBER() OVER (ORDER BY amount) AS rn,
           COUNT(*)     OVER ()                AS total
    FROM orders
),
quartiles AS (
    SELECT MAX(CASE WHEN rn = (total + 3) / 4         THEN amount END) AS q1,   -- 정수 나눗셈: 올림에 해당
           MAX(CASE WHEN rn = total - (total + 3) / 4 + 1 THEN amount END) AS q3
    FROM ranked
)
SELECT q1, q3, q3 - q1 AS iqr,
       q1 - 1.5 * (q3 - q1) AS lower_bound,
       q3 + 1.5 * (q3 - q1) AS upper_bound
FROM quartiles;

-- 4) IQR 기준으로 이상치 주문 표시 (정상 / 너무 큼 / 너무 작음)
WITH ranked AS (
    SELECT amount,
           ROW_NUMBER() OVER (ORDER BY amount) AS rn,
           COUNT(*)     OVER ()                AS total
    FROM orders
),
quartiles AS (
    SELECT MAX(CASE WHEN rn = (total + 3) / 4         THEN amount END) AS q1,
           MAX(CASE WHEN rn = total - (total + 3) / 4 + 1 THEN amount END) AS q3
    FROM ranked
)
SELECT o.order_id, o.customer, o.amount,
       CASE WHEN o.amount > q.q3 + 1.5 * (q.q3 - q.q1) THEN '너무 큼'
            WHEN o.amount < q.q1 - 1.5 * (q.q3 - q.q1) THEN '너무 작음'
            ELSE '정상' END AS status
FROM orders o
CROSS JOIN quartiles q
ORDER BY o.order_id;

-- 5) 이상치를 뺀 평균과 비교하기
WITH ranked AS (
    SELECT amount,
           ROW_NUMBER() OVER (ORDER BY amount) AS rn,
           COUNT(*)     OVER ()                AS total
    FROM orders
),
quartiles AS (
    SELECT MAX(CASE WHEN rn = (total + 3) / 4         THEN amount END) AS q1,
           MAX(CASE WHEN rn = total - (total + 3) / 4 + 1 THEN amount END) AS q3
    FROM ranked
)
SELECT ROUND(AVG(o.amount), 0) AS avg_all,
       ROUND(AVG(CASE WHEN o.amount BETWEEN q.q1 - 1.5 * (q.q3 - q.q1)
                                        AND q.q3 + 1.5 * (q.q3 - q.q1)
                      THEN o.amount END), 0) AS avg_without_outliers
FROM orders o
CROSS JOIN quartiles q;

-- 연습 문제
-- 1) 2번 쿼리의 기준을 평균 ± 3 표준편차(제곱 비교로는 9 * 분산)로 바꿔 보세요. 이상치가 몇 건 남나요?
-- 2) IQR 이상치를 제외한 주문만으로 고객별(customer) 주문 금액 합계를 구해 보세요.
