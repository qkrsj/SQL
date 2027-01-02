# sql-daily

SQL 기초부터 매일 한 파일씩 연습하는 저장소입니다.

## 진행 방식
- 파일명: `dayNN_주제.sql`
- 각 파일에 개념 설명(주석), 예제 쿼리, 연습 문제 포함

## 커리큘럼
| Day | 주제 |
|-----|------|
| 01 | SELECT 기초 (완료) |
| 02 | WHERE 조건 (완료) |
| 03 | ORDER BY, LIMIT (완료) |
| 04 | 집계 함수 (COUNT, SUM, AVG) (완료) |
| 05 | GROUP BY, HAVING (완료) |
| 06 | INNER JOIN (완료) |
| 07 | LEFT / RIGHT JOIN (완료) |
| 08 | 서브쿼리 (완료) |
| 09 | INSERT / UPDATE / DELETE (완료) |
| 10 | CREATE TABLE, 제약조건 (완료) |
| 11 | CASE WHEN (조건 분기) (완료) |
| 12 | 문자열 함수 (LENGTH, SUBSTR, TRIM, REPLACE) (완료) |
| 13 | 날짜 함수 (날짜 비교, 추출, 더하기, 차이) (완료) |
| 14 | 윈도우 함수 (ROW_NUMBER, RANK, 누적합, LAG/LEAD) (완료) |
| 15 | 인덱스 (CREATE INDEX, UNIQUE, 복합 인덱스) (완료) |
| 16 | 뷰 (CREATE VIEW, 집계 뷰, DROP VIEW) (완료) |
| 17 | 트랜잭션 (BEGIN, COMMIT, ROLLBACK) (완료) |
| 18 | 집합 연산 (UNION, UNION ALL) (완료) |
| 19 | CTE (WITH 절, 다중 CTE) (완료) |
| 20 | NULL 처리 (IS NULL, COALESCE, NULLIF) (완료) |
| 21 | 셀프 조인 (SELF JOIN, 직원-상사, 같은 테이블 비교) (완료) |
| 22 | 상관 서브쿼리 (EXISTS, NOT EXISTS, NOT IN의 NULL 함정) (완료) |
| 23 | 조건부 집계와 피벗 (SUM(CASE WHEN), 조건별 개수, 취소율) (완료) |
| 24 | 중복 데이터 찾기와 제거 (DISTINCT, GROUP BY HAVING, DELETE) (완료) |
| 25 | 그룹별 Top N (ROW_NUMBER, RANK, 상관 서브쿼리) (완료) |
| 26 | CROSS JOIN (모든 조합, 빠진 조합 찾기, CROSS JOIN + LEFT JOIN) (완료) |
| 27 | 재귀 CTE (WITH RECURSIVE, 숫자·날짜 목록, 조직도 계층) (완료) |
| 28 | 윈도우 함수 심화 (ROWS BETWEEN 프레임, 이동 평균, NTILE, FIRST_VALUE/LAST_VALUE) (완료) |
| 29 | 연속 구간 찾기 (Gaps and Islands, ROW_NUMBER 차이, LAG로 빠진 구간) (완료) |
| 30 | 교집합과 차집합 (INTERSECT, EXCEPT, 대칭 차집합, IN/NOT IN 대체) (완료) |
| 31 | 숫자 계산과 형변환 (ROUND, ABS, %, 정수 나눗셈 함정, CAST) (완료) |
| 32 | 문자열 연결과 그룹 문자열 (||, COALESCE, GROUP_CONCAT, DISTINCT) (완료) |
| 33 | 비율과 점유율 (SUM() OVER (), PARTITION BY 점유율, 누적 비율, 파레토) (완료) |
| 34 | 전월 대비 증감률 (LAG/LEAD, 증감액·증감률, NULLIF 0 나누기 방지, FIRST_VALUE 지수) (완료) |
| 35 | 페이지네이션 (LIMIT/OFFSET, 정렬 기준 유일화, 전체 페이지 수, 키셋 페이징) (완료) |
| 36 | 범위 조인 (Non-equi JOIN, BETWEEN 조인, 구간표 매핑, 할인율 적용) (완료) |
| 37 | INSERT ... SELECT와 서브쿼리 UPDATE/DELETE (백업 복사, 스칼라·집계 서브쿼리 갱신, EXISTS 조건부 갱신) (완료) |
| 38 | 중앙값과 최빈값 (ROW_NUMBER·COUNT OVER 중앙값 공식, 부서별 중앙값, 최빈값 동점 처리) (완료) |
| 39 | 신규 고객 vs 재구매 고객 (MIN OVER 첫 주문일, 신규/재구매 구분, 월별 매출 분리, 재구매율) (완료) |
| 40 | 코호트 분석과 월별 리텐션 (첫 구매월 코호트, 경과 개월 계산, COUNT DISTINCT, 리텐션율) (완료) |
| 41 | RFM 고객 분석 (최근성·빈도·금액 집계, NTILE 점수화, 점수 합계 등급 CASE WHEN) (완료) |
| 42 | 재구매 주기 분석 (LAG 이전 주문일, 주문 간격 계산, 평균 재구매 주기, 이탈 위험 고객 CASE WHEN) (완료) |
| 43 | 장바구니 분석 (셀프 조인 상품 쌍, a<b 중복 제거, 지지도·신뢰도, 연관 상품 추천) (완료) |
| 44 | 퍼널 분석 (단계별 사용자 수, COUNT DISTINCT, LAG·FIRST_VALUE 전환율·이탈률, 사용자별 최대 단계) (완료) |
| 45 | A/B 테스트 결과 비교 (LEFT JOIN 전환율, 절대 차이 %p, 상대 개선율, 사용자당 매출 COALESCE) (완료) |
| 46 | 빠진 날짜 채우기 (재귀 CTE 달력, LEFT JOIN, COALESCE 0 처리, 주문 없는 날 찾기, 3일 이동 평균) (완료) |
| 47 | 세션 나누기 (LAG 시간 간격, 30분 기준 새 세션 표시, 누적합 세션 번호, 세션별 클릭 수·체류 시간) (완료) |
| 48 | 파레토 분석 (매출 순위·비중, 누적합 SUM OVER, 누적 비중, ABC 등급 CASE WHEN) (완료) |
| 49 | 이상치 탐지 (평균·분산 기준 제곱 비교, IQR 사분위 범위, 정상/너무 큼/너무 작음 표시, 이상치 제외 평균) (완료) |
| 50 | 활성 사용자 지표 (DAU·WAU·MAU, COUNT DISTINCT 중복 제거, 월별 평균 DAU, 고착도, 헤비/라이트 유저 구분) (완료) |
| 51 | 열을 행으로 바꾸기 (UNPIVOT, UNION ALL 이어 붙이기, 긴 표 집계, 상품별 최고 매출 월, COALESCE NULL 처리) (완료) |
| 52 | 재고 흐름 계산 (입출고 부호 처리, SUM OVER 누적 잔액, 현재 재고, 재고 부족 시점, 최저·최고 재고) (완료) |
| 53 | 겹치는 기간 찾기 (겹침 조건, 셀프 조인 충돌 쌍, 겹친 시간대, NOT EXISTS 빈 회의실, 동시 사용 수) (완료) |
| 54 | 변경 이력과 특정 시점 조회 (가격 이력, 현재 가격, 시점 가격, LEAD 적용 기간, 판매 시점 매출) (완료) |
| 55 | 데이터 품질 검사 (NULL 개수·비율, 중복 키 HAVING, 고아 행 LEFT JOIN·NOT EXISTS, 값 범위·미래 날짜, 검사 결과 요약표) (완료) |
| 56 | 모두 만족하는 대상 찾기 (관계 나눗셈, HAVING COUNT DISTINCT, 이중 NOT EXISTS, 빠진 항목 CROSS JOIN, 이수 현황) (완료) |
| 57 | 두 데이터 대조하기 (데이터 대사, 한쪽에만 있는 행, 금액 불일치, LEFT JOIN + UNION ALL, 중복 결제) (완료) |
| 58 | 전월 대비 순위 변동 (RANK 월별 순위, LAG 지난달 순위, 상승·하락·신규 판정, 최대 상승 상품, 상태별 건수) (완료) |
| 59 | 소계와 총계가 있는 보고서 (ROLLUP 대체, UNION ALL 소계·총계 행, 정렬용 level 열, 지역 비중, 합계 열·행 교차표) (완료) |
| 60 | 쉼표 문자열 행으로 펼치기 (INSTR·SUBSTR, 재귀 CTE 분리, 값별 인원 집계, 쉼표 개수로 개수 세기, 모두 보유 조건 HAVING) (완료) |
| 61 | JOIN 합계 부풀림 (팬아웃, 1:N 다중 조인, 먼저 집계 후 조인, SUM(DISTINCT) 함정, 행 수 점검) (완료) |
| 62 | 외래 키의 삭제·수정 동작 (ON DELETE CASCADE·SET NULL·RESTRICT, ON UPDATE CASCADE, 삭제 영향 확인) (완료) |
| 63 | 생성 열 (GENERATED ALWAYS AS, VIRTUAL·STORED, 자동 계산, ALTER TABLE 열 추가, 생성 열 인덱스) (완료) |
| 64 | 임시 테이블 (CREATE TEMPORARY TABLE AS SELECT, 중간 결과 재사용, 뷰·CTE와 차이, 세션 범위, DROP) (완료) |
| 65 | 원하는 순서대로 정렬하기 (ORDER BY CASE, 중요도 순, NULL 맨 뒤, 특정 값 우선, 순서표 조인) (완료) |
| 66 | 있으면 수정, 없으면 추가 (UPSERT, ON CONFLICT DO NOTHING·DO UPDATE, excluded, 재고 입고 누적, 방문 횟수 세기) (완료) |
| 67 | 지우지 않고 지운 것처럼 처리하기 (논리 삭제, deleted_at, IS NULL 조회, 복구, 뷰로 감추기, 오래된 행 물리 삭제) (완료) |
| 68 | 데이터가 바뀌면 자동으로 실행하기 (트리거, AFTER·BEFORE, NEW·OLD, 재고 자동 차감, 가격 변경 이력, WHEN 조건, RAISE로 차단) (완료) |
| 69 | 상위 몇 %인지 구하기 (PERCENT_RANK, CUME_DIST, 상위 N% 추출, 반별 PARTITION BY, 상위 비율 등급 CASE WHEN) (완료) |
| 70 | 실행 계획 읽기와 복합 인덱스 설계 (EXPLAIN, SCAN·SEARCH, 컬럼 순서 등호→범위, leftmost prefix, 커버링 인덱스, 함수로 인한 인덱스 무력화) (완료) |
| 71 | JSON 데이터 다루기 (json_extract, json_each 배열 펼치기, json_group_array·object, json_set·json_remove, 생성 열 인덱스, 빈 배열 LEFT JOIN) (완료) |
| 72 | 겹치는 기간 찾기와 이중 예약 방지 (구간 겹침 조건, 셀프 조인, 윈도우 함수로 구간 병합, 실제 점유 일수, 겹침 방지 트리거) (완료) |
| 73 | 동시 수정 충돌 막기 (갱신 손실 재현, 원자적 상대 갱신, 조건부 UPDATE로 재고 초과 판매 방지, 낙관적 락 version 컬럼, changes() 충돌 감지, 비관적 락 방언) (완료) |
| 74 | 유효 기간 이력 테이블 (SCD Type 2, valid_from·valid_to 반개구간, 기존 행 종료 + 새 행 추가 트랜잭션, 시점 조회, LAG 변경 내역, LEAD로 gap·overlap 검증, 열린 행 1개 제약) (완료) |
| 75 | 부품 구성표(BOM) 전개와 순환 감지 (재귀 CTE, 수량 누적 곱, 말단 부품 합산, 역방향 추적, 경로 문자열·깊이 제한·UNION 순환 방어, 순환 부품 찾기) (완료) |
| 76 | 서브쿼리 재작성과 실행 계획 비교 (상관 서브쿼리 → 윈도우·집계 JOIN, 고객별 최근 주문, NOT IN의 NULL 함정과 NOT EXISTS·LEFT JOIN, EXPLAIN QUERY PLAN 읽기, 동점 처리 차이) (완료) |
| 77 | 정규화와 이상 현상 (함수 종속, 갱신·삭제·삽입 이상 재현, HAVING COUNT(DISTINCT)로 종속 위반 탐지, 3NF 분해, 양방향 EXCEPT 무손실 검증, 외래 키) (완료) |
| 78 | 복식부기 원장 정합성과 역분개 (차변=대변 HAVING 검증, 시산표, 계정 유형별 잔액 CASE, SUM OVER 누적 잔액, reversal_of 역분개 쌍 검증, 유효 전표 뷰, 확정 시 균형 강제 트리거) (완료) |
| 79 | 중복 레코드 탐지와 안전한 병합 (LOWER(TRIM) 정규화 키, ROW_NUMBER·FIRST_VALUE 대표 행 선정, dup_map 매핑 테이블, 자식 행 재연결, COALESCE 속성 병합, 합계·고아 행 검증, 식 UNIQUE 인덱스, rowid로 완전 중복 제거, MySQL 1093 우회) (완료) |
| 80 | 트랜잭션 격리 수준과 쓰기 왜곡 (더티·반복 불가·팬텀 읽기, 스냅샷 격리의 한계, 쓰기 왜곡 재현, 조건부 UPDATE, 충돌 물질화와 CHECK 제약, UPDATE OR IGNORE, 방언별 격리 수준 차이) (완료) |
| 81 | 커버링·부분·표현식 인덱스와 sargable 조건 (EXPLAIN QUERY PLAN으로 SCAN vs SEARCH 비교, COVERING INDEX, 컬럼에 함수 씌우기 vs 반열린 구간, LOWER() 표현식 인덱스, WHERE 조건 부분 인덱스, 중복 인덱스 정리, 방언별 INCLUDE·함수 인덱스) (완료) |
