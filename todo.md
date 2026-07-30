# WeekBlocks — 할 일 목록

## 완료
- [x] 백로그 리스트 + 드래그 앤 드롭 (BacklogItem 모델, BacklogView, DayColumn 드롭 타깃)
- [x] 날짜 가독성 개선 — 주간 헤더 확대(연도·상대주차), 요일 칸에 날짜 숫자 + 오늘 강조
- [x] 백로그 추천 칩 — 백지에서 시작하지 않도록 자주 쓰는 할 일 원탭 추가 (SuggestionChip)
- [x] 백로그 카테고리 — BacklogCategory 모델(안정 uuid 참조), 카테고리 관리 시트(추가/이름·색상·아이콘 편집/삭제), 필터 칩, 항목별 지정·태그 표시

## 기능 개발

### v1 완성
- [ ] ConcretenessChecker Level 2 — 숫자/측정 가능한 패턴용 정규식 추가 (`...개 완성`, `...정리한다` 등)
- [ ] ConcretenessChecker Level 3 — Claude API 판정 ("이 성공 기준이 2분 안에 검증 가능한가?")

### v2
- [ ] 시간 그리드 — 현재 아침/오후/저녁/심야 밴드 → 픽셀 매핑 시간별 그리드
- [ ] 블록 드래그 이동 — 날짜 간 블록 이동 지원
- [ ] 반복 계획 블록 — 루틴처럼 매주 반복되는 계획 블록
- [ ] iCloud 동기화 — `ModelConfiguration` → `.automatic` CloudKit 전환
- [ ] 알림 — 다가오는 블록에 대한 리마인더 발송
- [ ] 메뉴바 위젯 — "다음 블록 23분 후: ..." 형식의 컴패니언 위젯

## 기타
- [ ] Xcode 프로젝트 파일(`.xcodeproj`) 세팅 정비
- [ ] README 영문/한글 이중 문서화

---
_업데이트: 2026-05-17_
