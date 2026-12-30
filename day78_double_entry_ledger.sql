-- Day 78: 복식부기 원장의 정합성 검증과 역분개 (차변=대변 검증, 시산표, 누적 잔액, 역분개, 확정 트리거)
-- 목표: 모든 거래를 "차변 합 = 대변 합" 인 전표로 기록하는 복식부기 구조를 SQL 로 설계하고,
--       불균형 전표 탐지 · 시산표 · 계정별 누적 잔액 · 역분개(취소) 처리 · 확정 시 정합성 차단 트리거를 구현한다.

-- 개념 설명
--   복식부기: 거래 하나(전표)는 두 줄 이상의 분개 행으로 쓰고, 차변(debit) 합계와 대변(credit) 합계가 반드시 같다.
--   계정 유형별 "정상 잔액" 방향
--     자산(ASSET)·비용(EXPENSE)          : 차변이 늘어나면 잔액 증가  → 잔액 = 차변 - 대변
--     부채(LIABILITY)·자본(EQUITY)·수익(REVENUE) : 대변이 늘어나면 잔액 증가 → 잔액 = 대변 - 차변
--   시산표(trial balance): 계정별 차변·대변 합계를 모은 표. 전체 차변 합 = 전체 대변 합이어야 정상이다.
--     합이 어긋나면 어딘가에 불균형 전표가 있다는 뜻이므로 전표 단위로 GROUP BY ... HAVING 으로 좁혀 간다.
--   역분개(reversal): 확정된 전표는 UPDATE/DELETE 하지 않는다(감사 추적). 대신 차변·대변을 뒤집은 새 전표를 추가해 취소하고
--     올바른 전표를 다시 입력한다. reversal_of 열로 "어느 전표를 취소하는지" 연결한다. (이력을 지우지 않는 관리 방식)
--   표 구조 설계 포인트
--     - 금액 열을 debit/credit 두 열로 나누고 CHECK 로 "둘 중 하나만 양수" 를 강제하면 부호 실수를 막을 수 있다.
--     - 전표 헤더(journal)와 분개 행(journal_lines)을 분리하면 날짜·적요는 한 번만 저장된다(Day 77 정규화).
--     - "행을 넣는 시점" 에는 균형을 검사할 수 없다(첫 행만 들어간 순간은 늘 불균형). 그래서 DRAFT → POSTED(확정) 상태 변경 시점에
--       트리거로 검사한다.
--   [방언 차이] 트리거의 오류 발생: SQLite 는 SELECT RAISE(ABORT, '메시지'), MySQL 은 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '메시지'.
--     MySQL 에서 트리거를 만들 때는 DELIMITER // ... END // DELIMITER ; 로 감싼다.
--     윈도우 함수(SUM OVER)는 SQLite 3.25+, MySQL 8.0+ 에서 사용 가능하다.
--     날짜는 TEXT 'YYYY-MM-DD' 로 저장해 문자열 정렬이 곧 날짜 정렬이 되게 했다.

DROP TRIGGER IF EXISTS trg_post_check;
DROP VIEW  IF EXISTS v_effective_lines;
DROP TABLE IF EXISTS journal_lines;
DROP TABLE IF EXISTS journal;
DROP TABLE IF EXISTS accounts;

CREATE TABLE accounts (
    acct_id INTEGER PRIMARY KEY,
    name    TEXT NOT NULL,
    type    TEXT NOT NULL CHECK (type IN ('ASSET', 'LIABILITY', 'EQUITY', 'REVENUE', 'EXPENSE'))
);

CREATE TABLE journal (
    jid         INTEGER PRIMARY KEY,
    jdate       TEXT NOT NULL,
    memo        TEXT NOT NULL,
    status      TEXT NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT', 'POSTED')),
    reversal_of INTEGER REFERENCES journal (jid)   -- 이 전표가 취소하는 원 전표 (NULL 이면 일반 전표)
);

CREATE TABLE journal_lines (
    line_id INTEGER PRIMARY KEY,
    jid     INTEGER NOT NULL REFERENCES journal (jid),
    acct_id INTEGER NOT NULL REFERENCES accounts (acct_id),
    debit   INTEGER NOT NULL DEFAULT 0,
    credit  INTEGER NOT NULL DEFAULT 0,
    CHECK (debit >= 0 AND credit >= 0 AND (debit = 0 OR credit = 0) AND debit + credit > 0)
);

INSERT INTO accounts VALUES
(1, '현금',       'ASSET'),
(2, '외상매출금', 'ASSET'),
(3, '자본금',     'EQUITY'),
(4, '매출',       'REVENUE'),
(5, '임차료',     'EXPENSE'),
(6, '급여',       'EXPENSE');

-- 전표 1~7 (처음에는 모두 DRAFT 로 입력)
INSERT INTO journal (jid, jdate, memo, reversal_of) VALUES
(1, '2026-12-01', '자본금 납입',                 NULL),
(2, '2026-12-03', '현금 매출',                   NULL),
(3, '2026-12-05', '12월 임차료 (금액 오기입)',   NULL),
(4, '2026-12-10', '외상 매출',                   NULL),
(5, '2026-12-15', '급여 지급 (입력 실수)',       NULL),
(6, '2026-12-20', '전표 3 역분개',               3),
(7, '2026-12-20', '12월 임차료 재입력',          NULL);

INSERT INTO journal_lines (jid, acct_id, debit, credit) VALUES
(1, 1, 1000000,       0), (1, 3,       0, 1000000),
(2, 1,  300000,       0), (2, 4,       0,  300000),
(3, 5,  100000,       0), (3, 1,       0,  100000),
(4, 2,  200000,       0), (4, 4,       0,  200000),
(5, 6,  150000,       0), (5, 1,       0,  140000),   -- 대변이 1 만 원 모자란 불균형 전표
(6, 1,  100000,       0), (6, 5,       0,  100000),   -- 전표 3 의 차변·대변을 뒤집음
(7, 5,  120000,       0), (7, 1,       0,  120000);

-- 1) 불균형 전표 탐지: 전표 단위로 차변 합과 대변 합을 비교
SELECT jid, SUM(debit) AS debit_sum, SUM(credit) AS credit_sum, SUM(debit) - SUM(credit) AS diff
FROM journal_lines
GROUP BY jid
HAVING SUM(debit) <> SUM(credit);
-- 결과: (5, 150000, 140000, 10000)

-- 2) 전체 합 대조 (시산표의 맨 아래 줄): 불균형 전표 때문에 차변이 대변보다 1 만 원 많다
SELECT SUM(debit) AS total_debit, SUM(credit) AS total_credit, SUM(debit) - SUM(credit) AS diff
FROM journal_lines;
-- 결과: (1970000, 1960000, 10000)

-- 3) 시산표: 계정별 차변·대변 합계와 정상 방향 기준 잔액 (CASE 로 계정 유형에 따라 부호를 결정)
SELECT a.name,
       a.type,
       SUM(l.debit)  AS debit_sum,
       SUM(l.credit) AS credit_sum,
       CASE WHEN a.type IN ('ASSET', 'EXPENSE')
            THEN SUM(l.debit) - SUM(l.credit)
            ELSE SUM(l.credit) - SUM(l.debit) END AS balance
FROM accounts a
JOIN journal_lines l ON l.acct_id = a.acct_id
GROUP BY a.acct_id, a.name, a.type
ORDER BY a.acct_id;
-- 결과: (현금, ASSET, 1400000, 360000, 1040000), (외상매출금, ASSET, 200000, 0, 200000),
--       (자본금, EQUITY, 0, 1000000, 1000000), (매출, REVENUE, 0, 500000, 500000),
--       (임차료, EXPENSE, 220000, 100000, 120000), (급여, EXPENSE, 150000, 0, 150000)
-- 해석: 임차료 잔액 120000 = 오기입 100000 을 역분개로 지우고 올바른 120000 만 남긴 값이다.

-- 4) 현금 계정의 날짜별 누적 잔액: 같은 날 여러 전표를 하루로 묶은 뒤 SUM OVER 로 누적
SELECT jdate,
       SUM(day_net) OVER (ORDER BY jdate) AS cash_balance
FROM (
    SELECT j.jdate, SUM(l.debit - l.credit) AS day_net
    FROM journal_lines l
    JOIN journal j ON j.jid = l.jid
    WHERE l.acct_id = 1
    GROUP BY j.jdate
)
ORDER BY jdate;
-- 결과: (2026-12-01, 1000000), (2026-12-03, 1300000), (2026-12-05, 1200000),
--       (2026-12-15, 1060000), (2026-12-20, 1040000)
-- 12-20 은 역분개(+100000)와 재입력(-120000)이 한 날에 합쳐져 순 -20000 이 반영된 값이다.

-- 5) 역분개 쌍 확인: 취소 전표와 원 전표의 금액이 계정별로 정확히 반대인지 검증
--    원 전표 행(o)의 차변이 취소 전표 행(r)의 대변과, 대변이 차변과 같아야 한다.
SELECT r.jid AS reversal_jid, r.reversal_of AS original_jid,
       SUM(CASE WHEN ol.acct_id = rl.acct_id AND ol.debit = rl.credit AND ol.credit = rl.debit THEN 1 ELSE 0 END) AS matched_pairs,
       (SELECT COUNT(*) FROM journal_lines WHERE jid = r.reversal_of) AS original_lines
FROM journal r
JOIN journal_lines rl ON rl.jid = r.jid
JOIN journal_lines ol ON ol.jid = r.reversal_of AND ol.acct_id = rl.acct_id
WHERE r.reversal_of IS NOT NULL
GROUP BY r.jid, r.reversal_of;
-- 결과: (6, 3, 2, 2)  -- 2 쌍이 모두 일치 → 완전한 역분개

-- 6) 취소된 전표와 취소 전표를 제외한 "유효 전표" 뷰: 보고서에서 역분개 쌍을 걷어낼 때 사용
CREATE VIEW v_effective_lines AS
SELECT l.*
FROM journal_lines l
JOIN journal j ON j.jid = l.jid
WHERE j.reversal_of IS NULL                                            -- 취소 전표 자신은 제외
  AND NOT EXISTS (SELECT 1 FROM journal r WHERE r.reversal_of = j.jid); -- 취소당한 원 전표도 제외

SELECT a.name, SUM(l.debit) AS debit_sum, SUM(l.credit) AS credit_sum
FROM accounts a
JOIN v_effective_lines l ON l.acct_id = a.acct_id
WHERE a.acct_id IN (1, 5)
GROUP BY a.acct_id, a.name
ORDER BY a.acct_id;
-- 결과: (현금, 1300000, 260000), (임차료, 120000, 0)
-- 시산표(3)와 잔액은 같지만(현금 1040000, 임차료 120000) 역분개 쌍이 사라져 합계 규모가 작아진다.

-- 7) 확정(POSTED) 시점에 균형을 강제하는 트리거: 불균형이거나 분개 행이 2줄 미만이면 확정을 막는다
CREATE TRIGGER trg_post_check
BEFORE UPDATE OF status ON journal
WHEN NEW.status = 'POSTED'
BEGIN
    SELECT RAISE(ABORT, '차변과 대변의 합이 같지 않습니다')
    WHERE (SELECT COALESCE(SUM(debit) - SUM(credit), 0) FROM journal_lines WHERE jid = NEW.jid) <> 0;
    SELECT RAISE(ABORT, '분개 행이 2줄 미만입니다')
    WHERE (SELECT COUNT(*) FROM journal_lines WHERE jid = NEW.jid) < 2;
END;

-- 아래 문장은 오류로 거절된다. (전표 5 는 차변 150000, 대변 140000)
-- UPDATE journal SET status = 'POSTED' WHERE jid = 5;   -- 오류: 차변과 대변의 합이 같지 않습니다

-- 8) 균형 잡힌 전표만 확정: 불균형 전표 5 는 제외하고 한 번에 처리
UPDATE journal
SET status = 'POSTED'
WHERE jid IN (
    SELECT jid FROM journal_lines GROUP BY jid HAVING SUM(debit) = SUM(credit) AND COUNT(*) >= 2
);

SELECT status, COUNT(*) AS cnt FROM journal GROUP BY status ORDER BY status;
-- 결과: (DRAFT, 1), (POSTED, 6)

-- 9) 전표 5 를 바로잡은 뒤 확정: 대변 금액을 150000 으로 고치면 트리거를 통과한다 (아직 DRAFT 이므로 수정 가능)
UPDATE journal_lines SET credit = 150000 WHERE jid = 5 AND acct_id = 1;
UPDATE journal SET status = 'POSTED' WHERE jid = 5;

SELECT COUNT(*) AS unbalanced_cnt
FROM (SELECT jid FROM journal_lines GROUP BY jid HAVING SUM(debit) <> SUM(credit));
-- 결과: (0)

SELECT SUM(debit) AS total_debit, SUM(credit) AS total_credit FROM journal_lines;
-- 결과: (1970000, 1970000)  -- 시산표가 맞아떨어진다

-- 연습 문제
-- 1) POSTED 전표의 분개 행은 수정·삭제할 수 없어야 한다. journal_lines 에 BEFORE UPDATE / BEFORE DELETE 트리거를 만들어
--    소속 전표가 POSTED 이면 RAISE(ABORT, ...) 로 막고, 전표 1 의 금액을 UPDATE 해 보며 차단되는지 확인하시오.
--    (힌트: WHEN (SELECT status FROM journal WHERE jid = OLD.jid) = 'POSTED')
-- 2) 손익계산서 쿼리를 작성하시오. v_effective_lines 를 사용해 REVENUE 합계(대변-차변), EXPENSE 합계(차변-대변), 순이익을 한 행으로 구하고,
--    월별로 나누려면 journal.jdate 의 앞 7글자(SUBSTR(jdate, 1, 7))로 그룹을 지으면 된다. 12월 순이익은 얼마인가?
