-- Day 75: 부품 구성표(BOM) 전개와 순환 감지 (재귀 CTE, 수량 누적 곱, 최하위 부품 합산, 역방향 추적, 순환 참조 차단)
-- 목표: 재귀 CTE 로 "부품 안의 부품" 구조를 끝까지 펼치면서 수량을 곱해 내려가고,
--       필요한 말단 부품 총량을 구하며, 데이터에 순환(A→B→A)이 생겼을 때 무한 반복을 막는 방법을 익힌다.

-- 개념 설명
--   BOM(Bill Of Materials): 어떤 부품(parent)을 만들려면 하위 부품(child)이 몇 개(qty) 필요한지 적은 표다.
--     하위 부품이 다시 상위 부품이 될 수 있어 깊이가 정해져 있지 않으므로 재귀 CTE 가 필요하다.
--   수량 전개: 재귀 단계에서 "누적 수량 * 이번 단계 수량" 을 계산한다.
--     자전거 1대 → 바퀴 2개 → 바퀴 1개당 스포크 36개 ⇒ 스포크 2 * 36 = 72개
--   말단 부품: 다른 행의 parent 로 등장하지 않는 부품(NOT IN (SELECT parent ...)). 실제로 사 와야 하는 자재다.
--     같은 부품(나사)이 여러 경로에 나타나므로 GROUP BY 로 경로별 수량을 합산한다.
--   역방향 추적(where-used): child → parent 방향으로 재귀하면 "이 부품이 어디에 쓰이는가" 를 알 수 있다.
--   순환 감지: 데이터 오류로 A→B→A 가 생기면 UNION ALL 재귀는 끝나지 않는다. 대응 방법 3가지
--     ① 깊이 제한(WHERE depth < N)  ② 지나온 경로 문자열에 이미 있으면 중단  ③ UNION(중복 제거)으로 같은 행 재방문 차단
--     ※ ③ 은 행 전체가 같아야 중복이므로, 수량이나 깊이처럼 계속 바뀌는 열이 있으면 막지 못한다. 방문 대상만 담을 때 쓴다.
--   [방언 차이] WITH RECURSIVE 는 SQLite·MySQL 8·PostgreSQL 공통이다(SQL Server 는 RECURSIVE 키워드 없이 WITH).
--     문자열 연결은 SQLite·PostgreSQL 이 ||, MySQL 은 CONCAT() 이다(MySQL 은 sql_mode 에 PIPES_AS_CONCAT 이 있어야 ||).
--     INSTR(문자열, 찾을값) 은 SQLite·MySQL 공통이며 PostgreSQL 은 POSITION(찾을값 IN 문자열) 을 쓴다.
--     MySQL 은 재귀 깊이가 cte_max_recursion_depth(기본 1000)로 제한되고, PostgreSQL 은 제한이 없어 순환 시 계속 돈다.

DROP TABLE IF EXISTS bom;

CREATE TABLE bom (
    parent TEXT NOT NULL,
    child  TEXT NOT NULL,
    qty    INTEGER NOT NULL CHECK (qty > 0),
    PRIMARY KEY (parent, child)
);

INSERT INTO bom (parent, child, qty) VALUES
('자전거',     '프레임',     1),
('자전거',     '바퀴',       2),
('자전거',     '핸들세트',   1),
('바퀴',       '림',         1),
('바퀴',       '스포크',    36),
('바퀴',       '타이어세트', 1),
('타이어세트', '타이어',     1),
('타이어세트', '튜브',       1),
('핸들세트',   '핸들바',     1),
('핸들세트',   '나사',       4),
('프레임',     '파이프',     3),
('프레임',     '나사',       8);

-- 1) 자전거 1대를 끝까지 전개: 깊이, 누적 수량, 경로
WITH RECURSIVE tree(item, qty, depth, path) AS (
    SELECT '자전거', 1, 0, '자전거'
    UNION ALL
    SELECT b.child, t.qty * b.qty, t.depth + 1, t.path || ' > ' || b.child
    FROM tree t
    JOIN bom b ON b.parent = t.item
)
SELECT depth, item, qty, path
FROM tree
ORDER BY path;
-- 결과: (0, 자전거,     1,  자전거)
--       (1, 바퀴,       2,  자전거 > 바퀴)
--       (2, 림,         2,  자전거 > 바퀴 > 림)
--       (2, 스포크,    72,  자전거 > 바퀴 > 스포크)
--       (2, 타이어세트, 2,  자전거 > 바퀴 > 타이어세트)
--       (3, 타이어,     2,  자전거 > 바퀴 > 타이어세트 > 타이어)
--       (3, 튜브,       2,  자전거 > 바퀴 > 타이어세트 > 튜브)
--       (1, 프레임,     1,  자전거 > 프레임)
--       (2, 나사,       8,  자전거 > 프레임 > 나사)
--       (2, 파이프,     3,  자전거 > 프레임 > 파이프)
--       (1, 핸들세트,   1,  자전거 > 핸들세트)
--       (2, 나사,       4,  자전거 > 핸들세트 > 나사)
--       (2, 핸들바,     1,  자전거 > 핸들세트 > 핸들바)
--   ※ 나사는 두 경로(프레임 8개, 핸들세트 4개)에 따로 나온다. path 로 정렬하면 트리 모양으로 읽힌다.

-- 2) 자전거 1대에 필요한 말단 부품(구매 자재) 총량: 경로별 수량을 부품별로 합산
WITH RECURSIVE tree(item, qty) AS (
    SELECT '자전거', 1
    UNION ALL
    SELECT b.child, t.qty * b.qty
    FROM tree t
    JOIN bom b ON b.parent = t.item
)
SELECT item, SUM(qty) AS total_qty
FROM tree
WHERE item NOT IN (SELECT parent FROM bom)      -- 하위 부품이 없는 말단만
GROUP BY item
ORDER BY total_qty DESC, item;
-- 결과: (스포크, 72)
--       (나사,   12)     ← 8 + 4
--       (파이프,  3)
--       (림,      2)
--       (타이어,  2)
--       (튜브,    2)
--       (핸들바,  1)

-- 3) 시작 부품과 수량만 바꾸면 주문 계산이 된다: 바퀴 1개만 만들 때 필요한 자재
WITH RECURSIVE tree(item, qty) AS (
    SELECT '바퀴', 1
    UNION ALL
    SELECT b.child, t.qty * b.qty
    FROM tree t
    JOIN bom b ON b.parent = t.item
)
SELECT item, SUM(qty) AS total_qty
FROM tree
WHERE item NOT IN (SELECT parent FROM bom)
GROUP BY item
ORDER BY item;
-- 결과: (림, 1)
--       (스포크, 36)
--       (타이어, 1)
--       (튜브, 1)

-- 4) 역방향 추적: 나사가 쓰이는 모든 상위 부품과, 나사에서 몇 단계 위인지
WITH RECURSIVE up(item, depth) AS (
    SELECT '나사', 0
    UNION ALL
    SELECT b.parent, u.depth + 1
    FROM up u
    JOIN bom b ON b.child = u.item
)
SELECT item, MIN(depth) AS levels_up
FROM up
WHERE depth > 0
GROUP BY item
ORDER BY levels_up, item;
-- 결과: (프레임,   1)
--       (핸들세트, 1)
--       (자전거,   2)     ← 두 경로로 도달하므로 MIN 으로 가장 가까운 단계만 남긴다
--   ※ 나사 단가가 오르면 영향받는 완제품은 무엇인가? 같은 질문에 쓰는 패턴이다.

-- 5) 순환 참조 만들기: 튜브 안에 자전거가 들어 있다는 잘못된 데이터 입력
--    (PRIMARY KEY 와 CHECK 로는 이런 논리 오류를 막지 못한다)
INSERT INTO bom (parent, child, qty) VALUES ('튜브', '자전거', 1);
--    이 상태에서 1)번 쿼리를 그대로 돌리면 자전거 > 바퀴 > 타이어세트 > 튜브 > 자전거 > ... 로 끝없이 이어진다.

-- 6) 방어 ①: 깊이 제한. 순환이 있어도 멈추지만 중복된 행이 깊이 한계까지 쌓인다.
WITH RECURSIVE tree(item, depth) AS (
    SELECT '자전거', 0
    UNION ALL
    SELECT b.child, t.depth + 1
    FROM tree t
    JOIN bom b ON b.parent = t.item
    WHERE t.depth < 5
)
SELECT COUNT(*) AS row_count, MAX(depth) AS max_depth
FROM tree;
-- 결과: (17, 5)      ← 순환이 없었다면 13행(깊이 3)에서 끝났을 전개가 17행으로 늘어난다

-- 7) 방어 ②: 경로 문자열로 순환 지점 찾기. 이미 지나온 부품이 다시 나오면 is_cycle = 1 로 표시하고 거기서 멈춘다.
--    경로를 ',자전거,바퀴,' 처럼 양끝에 쉼표를 붙여 두면 INSTR 이 부분 일치(예: '나사' vs '나사못')를 잘못 잡지 않는다.
WITH RECURSIVE tree(item, depth, path, is_cycle) AS (
    SELECT '자전거', 0, ',자전거,', 0
    UNION ALL
    SELECT b.child, t.depth + 1, t.path || b.child || ',',
           INSTR(t.path, ',' || b.child || ',') > 0
    FROM tree t
    JOIN bom b ON b.parent = t.item
    WHERE t.is_cycle = 0                          -- 순환으로 표시된 행은 더 이상 전개하지 않는다
)
SELECT depth, item, path
FROM tree
WHERE is_cycle = 1;
-- 결과: (4, 자전거, ,자전거,바퀴,타이어세트,튜브,자전거,)
--   ※ 순환 경로가 그대로 나오므로 어디를 고쳐야 하는지 바로 알 수 있다.
--   ※ INSTR(...) > 0 은 참이면 1, 거짓이면 0 이다(SQLite·MySQL). PostgreSQL 은 boolean 이라 CASE WHEN 으로 감싼다.

-- 8) 방어 ③: UNION(중복 제거)은 "도달 가능한 부품 집합" 처럼 방문 대상만 모을 때 순환을 자동으로 끊어 준다.
WITH RECURSIVE reach(item) AS (
    SELECT '자전거'
    UNION                                          -- UNION ALL 이 아니라 UNION
    SELECT b.child
    FROM reach r
    JOIN bom b ON b.parent = r.item
)
SELECT COUNT(*) AS reachable_items
FROM reach;
-- 결과: (12)     ← 자전거 자신 + 하위 부품 11종. 순환이 있어도 같은 부품을 두 번 담지 않아 종료된다.

-- 9) 데이터 정합성 점검: 순환에 속한 부품을 전부 찾기 (자기 자신으로 돌아오는 부품)
WITH RECURSIVE tree(root, item, path, is_cycle) AS (
    SELECT parent, parent, ',' || parent || ',', 0 FROM bom
    UNION ALL
    SELECT t.root, b.child, t.path || b.child || ',',
           INSTR(t.path, ',' || b.child || ',') > 0
    FROM tree t
    JOIN bom b ON b.parent = t.item
    WHERE t.is_cycle = 0
)
SELECT DISTINCT root AS part_in_cycle
FROM tree
WHERE is_cycle = 1 AND item = root                 -- 출발 부품으로 되돌아온 경우만
ORDER BY part_in_cycle;
-- 결과: (바퀴)
--       (자전거)
--       (타이어세트)
--       (튜브)
--   ※ 순환 고리는 자전거 → 바퀴 → 타이어세트 → 튜브 → 자전거 이다. 고리 밖 부품(프레임 등)은 나오지 않는다.
--   ※ 정리: 순환 행만 지우면(DELETE FROM bom WHERE parent='튜브' AND child='자전거') 1)~4)번이 다시 정상 동작한다.

-- 연습 문제
-- 1) 5)에서 넣은 순환 행을 삭제한 뒤, 부품별 "단가" 표(part_price)를 새로 만들어 말단 부품에만 단가를 넣고
--    자전거 1대의 총 자재비를 구하시오. (힌트: 2)번의 말단 합산 결과를 part_price 와 JOIN 하여 SUM(total_qty * price))
-- 2) 순환이 없다는 가정 하에, 각 부품이 "가장 깊은 경로 기준으로 몇 단계 아래까지 내려가는지"(부품별 최대 깊이)를
--    모든 부품에 대해 한 번에 구하시오. (힌트: 모든 parent 를 시작점으로 삼는 9)번의 구조에 MAX(depth) 를 적용.
--    자전거는 3, 바퀴는 2, 타이어세트는 1, 말단 부품은 목록에서 제외)
