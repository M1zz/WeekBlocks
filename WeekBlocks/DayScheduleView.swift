//
//  DayScheduleView.swift
//  WeekBlocks
//
//  **하루를 세로로 넓게 편다.**
//
//  한 주 시간축은 일곱 요일을 한눈에 견주는 자리라 하루가 28pt 한 줄에 눌려 있다.
//  오늘 무엇을 몇 시에 하는지 정하려면 그 하루만 크게 펴 놓고 봐야 한다 — 시각이 위에서
//  아래로 흐르고, 겹치는 일정은 옆으로 나란히 선다(캘린더의 일 보기와 같은 결).
//
//  무엇을 어디에 적는지는 한 주 시간축과 같다 (→ SegmentActions). 방향만 세로다.
//

import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

struct DayScheduleView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let day: DayOfWeek
    let date: Date
    /// 이 요일의 고정 루틴.
    let routines: [Routine]
    /// 이 요일의 계획 블록.
    let blocks: [PlanBlock]
    var quotaRoutines: [Routine] = []
    /// 이 요일·주에서 숨긴 고정 루틴 (유령으로 그려 되살리기).
    var hiddenRoutines: [Routine] = []
    var occurrences: [RoutineOccurrence] = []
    var quotaPlacements: [QuotaPlacement] = []
    var weekStart: Date = .currentWeekStart
    /// 그릴 시간 범위. 수면을 숨기면 양끝이 잘린 창이 들어온다.
    var window: HourWindow = .full
    /// 수면을 숨기라고 했는데 다 접지 못한 까닭 (→ ContentView.sleepFoldNote). 다 접었으면 nil.
    var sleepNote: String? = nil
    /// 사람이 정한 열 — 1열(회사 막대 안) / 2열(오른쪽) (→ ColumnPin). 바뀌면 다시 놓는다.
    @AppStorage(ColumnPin.storageKey) private var columnPinsRaw = ""
    /// 열을 얼마나 아껴 쓰는가 — 자동 / 가능한 좁게 / 가능한 넓게 (→ ColumnMode).
    @AppStorage(ColumnMode.storageKey) private var columnMode: ColumnMode = .auto
    /// '아직 하는 중'이라고 답한 것 (→ StillGoing). 바뀌면 '끝냈나요?'를 거둔다.
    @AppStorage(StillGoing.storageKey) private var stillGoingRaw = ""
    var canPlan: Bool = true

    
    /// 할 일 카드·블록을 떨어뜨렸다. (드래그 토큰, 떨어뜨린 시각)
    var onDropBacklog: (String, Double) -> Void = { _, _ in }
    var onEditBlock: (PlanBlock) -> Void = { _ in }
    var onEditRoutine: (Routine, RoutineDayAction?) -> Void = { _, _ in }
    var onEditRoutineSchedule: (Routine) -> Void = { _ in }
    /// 빈 시간을 눌러 고를 수 있는 할 일 — 아직 요일을 안 정한 것.
    var candidates: [GapCandidate] = []
    /// 빈 시간에 새 블록을 세운다. (시작 시각, 빈 시간 길이 — **제안**이라 두 시간으로 깎인다, 제목)
    ///
    /// 제목은 채우기 판에 찾느라 쳐 둔 말이다. 찾는 할 일이 없어 새로 세우는 것이니
    /// 그 말이 곧 이름이다 — 창에서 처음부터 다시 치게 하지 않는다.
    var onAddBlock: (Double, Double, String) -> Void = { _, _, _ in }
    /// 채우기 판에서 할 일을 골랐다. (드래그 토큰, 시작 시각, 정한 길이 — nil이면 할 일 제 길이)
    ///
    /// 끌어다 놓는 길(`onDropBacklog`)과 달리 **길이를 여기서 정할 수 있다.**
    /// 다섯 시간 빈자리에 두 시간짜리를 "오늘은 한 시간만" 넣는 일이 실제로 잦다.
    var onFillGap: (String, Double, Double?) -> Void = { _, _, _ in }
    /// 빈 시간을 위아래로 훑어 범위를 그렸다. (시작 시각, 그린 길이, 판에 쳐 둔 제목)
    ///
    /// 사람이 손으로 그은 길이라 **그대로 쓴다** — `onAddBlock`처럼 깎지 않는다.
    var onDrawBlock: (Double, Double, String) -> Void = { _, _, _ in }
    /// 루틴 시간 **안**에 겹쳐 세운다. (시작 시각, 길이)
    ///
    /// 회사 09–18시 같은 띠는 하루를 통째로 덮고 있어서 그 안에는 누를 빈 시간이 없고,
    /// 그 위를 끌면 **회사 자체가** 움직인다. 이미 확보된 시간 안의 회의는 자유 시간을
    /// 더 쓰는 것이 아니므로 빈 시간을 만들어 낼 수도 없다 — 들어갈 길을 따로 낸다.
    var onAddWithinRoutine: (Double, Double) -> Void = { _, _ in }
    /// 시간표 **밖**의 받는 자리들 (오늘의 계획 판·할 일 목록). 계획 블록을 끌어 그 위에 놓을 수 있다.
    var zones: DayDragZones? = nil
    /// 블록을 할 일 목록에 놓았다 — 날짜를 무른다.
    var onReturnToBacklog: (PlanBlock) -> Void = { _ in }
    /// 블록을 오늘의 계획 판에 놓았다 — 시각만 무르고 그날에는 남긴다.
    var onClearTime: (PlanBlock) -> Void = { _ in }
    /// 그날의 무지개. 블록은 무지개에서 차지한 칸의 색으로 선다 (→ TodoLoad.colors).
    var todoLoad: TodoLoad? = nil
    /// 그날에 걸친 종일 막대 (→ AllDaySpan) — 앞날에 시작한 여러 날 일정도 들어온다.
    var allDaySpans: [AllDaySpan] = []
    /// 그날 하는 장기 플랜 중 아직 블록이 안 선 것 (→ RainbowEvent.occurs). 머리 밑 한 줄에 칩으로 선다.
    var plans: [RainbowEvent] = []
    var onOpenPlan: (RainbowEvent) -> Void = { _ in }

    /// 종일 한 줄의 색. 무지개 칸이 있으면 그 색, 없으면 예전처럼 검증 여부로.
    private func allDayTint(_ block: PlanBlock) -> Color {
        if block.isBackground { return .secondary }
        return todoLoad?.color(for: block) ?? (block.concreteVerified ? .accentColor : .orange)
    }

    /// 한 시간의 키. 알약과 글씨가 숨 쉴 자리가 있어야 말랑하게 읽힌다 —
    /// 30pt에 눌러 담았더니 30분짜리가 가는 띠가 되어 무엇인지보다 몇 칸인지가 먼저 보였다.
    static let hourHeight: CGFloat = 46
    /// 왼쪽 시각 글씨가 서는 폭.
    private static let gutter: CGFloat = 46
    /// 알약의 폭. 아이콘 하나가 가운데 들어가는 크기.
    private static let pillWidth: CGFloat = 34
    /// 한 줄이 차지하는 가장 작은 키. 알약 하나와 한 줄 글씨가 들어가는 만큼이다.
    ///
    /// ⚠️ 한때 38pt였다. 30분짜리(23pt)를 38pt로 늘려 그리다 보니 **시각으로는 09:00에 끝나는
    ///    일이 화면에서는 09:09까지 뻗어** 다음 일정과 겹친 것으로 계산됐고, 겹치면 나란히
    ///    세우는 규칙에 걸려 둘이 반쪽씩 갈라졌다. 키를 줄이고, 나란히 세울지는 **시각만 보고** 정한다.
    private static let minRowHeight: CGFloat = 22
    /// 하루 시간표 안의 자. 손잡이를 끌 때 손이 몇 시에 있는지 이 자로 잰다 —
    /// 손잡이마다 제 칸 기준으로 재면 칸이 움직이는 동안 기준도 같이 흔들린다.
    private static let trackSpace = "dayTrack"

    @State private var dragId: String?
    @State private var dragPy: CGFloat = 0
    /// 계획 블록은 옆으로도 따라온다 — 시간표 밖(오늘의 계획·할 일)으로 끌어낼 수 있다.
    @State private var dragPx: CGFloat = 0
    @State private var hoverId: String?
    @State private var dropTargeted = false
    /// 끌고 오는 손의 높이. 그 아래 빈 시간을 밝힌다.
    @State private var dropY: CGFloat?
    /// **끄는 알약이 놓일 시각.** 손을 떼면 여기 적힌다 — 알약의 자리, 옆에 뜨는 시각,
    /// 시각 칸의 표지가 모두 이 값 하나를 본다. 바뀌는 순간 손끝에 딸깍.
    /// (시간표 밖 판 위로 끌어냈으면 nil — 그때는 시각이 아니라 어디에 놓느냐의 문제다.)
    @State private var dragHour: Double?
    /// 가리키고 있는 빈 시간, 눌러서 열어 둔 빈 시간.
    @State private var hoverGap: String?
    @State private var openGap: String?
    /// 빈 시간을 훑어 범위를 그리는 중.
    @State private var scrub: GapScrub?
    /// 단단한 일정의 **안**(오른쪽 절반)을 훑어 그리는 중 (→ nestSurface).
    @State private var nestScrub: NestScrub?
    /// 손이 올라가 있는 '이 시간 안' 자리 — 어느 일정의 것인가 (`SegmentSource.key`).
    @State private var nestHover: String?
    /// 훑어 **잡아 둔** 시간. 손을 떼어도 남아서 양끝을 다시 끌 수 있다 (→ GapSelection).
    @State private var selection: GapSelection?
    /// 잡아 둔 시간을 통째로 옮기는 중 — 끌기 시작할 때의 시작 시각.
    @State private var moveOrigin: Double?
    /// 채우기 판의 찾는 말. 하나 넣어 판이 다시 열려도 남는다 — 같은 말로 이어서 고른다.
    @State private var gapSearch = ""
    /// 하나 넣은 뒤 **이 시각을 품은 빈 시간**에서 판을 다시 연다.
    ///
    /// 빈 시간은 알약이 하나 들어서는 순간 둘로 갈라지고 이름(`Connector.id`)이 바뀐다.
    /// 열어 둔 이름만 붙들고 있으면 판이 툭 닫혀서, 다섯 시간을 셋으로 채우려면 세 번 열어야 했다.
    /// 이름 대신 **시각**을 붙들었다가 새로 그려진 빈 시간에서 그 시각을 찾아 다시 연다.
    @State private var reopenGapAt: Double?
    /// 계획 블록 알약의 **아이콘 자리**(전역 좌표). 누른 자리가 아이콘이면 아이콘을 바꾼다.
    @State private var glyphFrames = GlyphFrames()
    /// 방금 놓인 알약. 한 번 부풀었다 내려앉는다 (→ LandingTracker).
    @State private var landing = LandingTracker()
    /// 일정이 다 드러났는가. 하루가 설 때 위에서부터 하나씩 톡톡 선다.
    @State private var drawn = false
    /// 분마다 바뀌는 '지금'. "끝냈나요?"가 일정이 끝나는 분에 서도록 다시 그리게 한다.
    @State private var minuteTick = Date()
    /// 펼쳐 둔 겹침 묶음(첫 조각의 id).
    @State private var openOverlap: String?
    /// 펼쳐 둔 세 줄 안내 (→ Crowd.key).
    @State private var openCrowd: String?
    /// '세 줄 그대로 두기'를 고른 자리. 기기에만 남긴다 — 보는 방식의 일이다.
    @AppStorage("dayCrowdKept") private var keptCrowdsRaw = ""
    private var keptCrowds: Set<String> { Set(keptCrowdsRaw.split(separator: "\n").map(String.init)) }

    private var isToday: Bool { Calendar.current.isDateInToday(date) }

    /// 겹친 시간을 누구 몫으로 세는가 (→ OverlapRule). 알약 옆 길이가 이것을 따른다.
    @AppStorage(OverlapRule.storageKey) private var overlapRule: OverlapRule = .keepOuter

    private var actions: SegmentActions {
        SegmentActions(context: context, day: day, weekStart: weekStart,
                       routines: routines, quotaRoutines: quotaRoutines,
                       occurrences: occurrences, quotaPlacements: quotaPlacements)
    }

    private var segments: [TimeSegment] {
        var startOverride: [String: Double] = [:]
        for o in occurrences where o.startHourOverride >= 0 { startOverride[o.routineName] = o.startHourOverride }
        var placement: [String: [Int: Double]] = [:]
        var hidden: [String: Set<Int>] = [:]
        for p in quotaPlacements {
            placement[p.routineName, default: [:]][p.sessionIndex] = p.startHour
            if p.hidden { hidden[p.routineName, default: []].insert(p.sessionIndex) }
        }
        return TimelineLayout.segments(routines: routines, blocks: blocks, quota: quotaRoutines,
                                       routineStartOverride: startOverride,
                                       quotaPlacement: placement, quotaHidden: hidden,
                                       hiddenRoutines: hiddenRoutines,
                                       blockColors: todoLoad?.colors ?? [:])
    }

    var body: some View {
        let segs = segments
        // 남은 시간은 한 주 시간축과 같은 셈이다 — 겹친 시간은 한 번만, 루틴 안 일정은 빼고.
        let free = max(0, 24 - TimelineLayout.unionLength(
            segs.filter { !$0.isNested && !$0.isGhost }.map { ($0.start, $0.end) }))
        let overbooked = routines.reduce(0) { $0 + $1.durationHours }
            + blocks.filter { !$0.withinRoutine }.reduce(0) { $0 + $1.durationHours } > 24.0001

        VStack(alignment: .leading, spacing: 14) {
            header(free: free, overbooked: overbooked)
            if let sleepNote {
                Label(sleepNote, systemImage: "moon.zzz")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            allDayStrip
            planStrip
            timeline(segs)
        }
        .onAppear {
            if reduceMotion { drawn = true; return }
            drawn = true
        }
        // 다른 날로 넘어가면 잡아 둔 시간은 놓는다 — 그 빈자리의 경계였다.
        .onChange(of: date) { _, _ in selection = nil; openGap = nil }
        // 오늘이면 분이 바뀔 때마다 다시 본다 — 일정이 끝나는 그 분에 "끝냈나요?"가 선다.
        .task(id: isToday) {
            while isToday, !Task.isCancelled {
                let second = Calendar.current.component(.second, from: Date())
                try? await Task.sleep(for: .seconds(60 - second))
                minuteTick = Date()
            }
        }
    }

    // MARK: 머리

    private func header(free: Double, overbooked: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(day.longLabel)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(isToday ? Color.blue : .primary)
            // 남은 시간은 말랑한 알약 하나 — 숫자가 표의 칸이 아니라 한마디로 읽힌다.
            HStack(spacing: 4) {
                Image(systemName: overbooked ? "exclamationmark.circle.fill" : "hourglass")
                    .font(.system(size: 10, weight: .bold))
                Text("남은 시간 \(fmtHours(free))h")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(overbooked ? Color.red : Color.accentColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background((overbooked ? Color.red : Color.accentColor).opacity(0.12), in: Capsule())
            .animation(Motion.number, value: free)

            hiddenChip

            columnModeMenu

            Spacer()
            // '블록 추가' 단추는 두지 않는다 — 요일에 일을 올리는 건 주간이 하는 일이다.
            // 여기서는 이미 올린 것을 실제로 한 시각으로 옮기는 것까지만 한다.
        }
    }

    /// **종일.** 시간을 차지하지 않는 블록은 자 위가 아니라 머리 밑 한 줄에 선다 (→ PlanBlock.isAllDay).
    /// 캘린더의 기념일·마감일이 한 시간을 잡아먹던 것을 풀었다 — 누르면 다듬고, 자 위로 끌면 그 시각의 일이 된다.
    @ViewBuilder
    private var allDayStrip: some View {
        // 앞날에 시작해 오늘까지 이어지는 여러 날 일정도 여기 선다 (→ AllDaySpan). 막대가 없으면(미리보기 등) 그날 블록만.
        let spans = allDaySpans.isEmpty
            ? AllDaySpan.spans(from: blocks) { _ in Calendar.current.startOfDay(for: date) }
            : allDaySpans
        if !spans.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("종일")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(spans) { span in
                                allDayChip(span)
                            }
                        }
                    }
                }
                dayOffAsk(spans)
            }
            .transition(.pop)
        }
    }

    /// **오늘의 장기 플랜.** 요일 반복 플랜은 시각이 없어 블록이 서지 않고, 그래서 일간에서 통째로 안 보였다.
    /// 그날 하는 것만 칩으로 세운다 — 누르면 플랜을 고치고, 자 위로 끌면 그 시각에 블록이 선다.
    /// 블록이 서면 칩은 거둔다 (→ ContentView.dayPlans). 무지개가 같은 일을 두 번 세지 않는 규칙과 같다.
    @ViewBuilder
    private var planStrip: some View {
        if !plans.isEmpty {
            HStack(spacing: 8) {
                Text("장기 플랜")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(plans, id: \.uuid) { plan in
                            planChip(plan)
                        }
                    }
                }
            }
            .transition(.pop)
        }
    }

    private func planChip(_ plan: RainbowEvent) -> some View {
        let tint = Color(hex: plan.colorHex) ?? .accentColor
        return Button { onOpenPlan(plan) } label: {
            HStack(spacing: 5) {
                Image(systemName: "rainbow")
                Text(plan.title)
                    .lineLimit(1)
                Text(RainbowEventFormat.hours(Self.planHours(plan, on: date)))
                    .monospacedDigit()
                    .opacity(0.7)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tint.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .draggable(Self.planToken(plan))
        .pointingCursor()
        .help(String(localized: "그날의 장기 플랜 — 눌러서 고치기 · 자 위로 끌면 그 시각에 블록으로 세움"))
    }

    /// 장기 플랜 칩을 끌 때 실리는 글자. 받는 쪽(ContentView.dropBacklogItem)이 같은 머리로 알아본다.
    static func planToken(_ plan: RainbowEvent) -> String { "rainbow:\(plan.uuid)" }

    /// 그날 이 플랜에 쓰는 시간 — 회차가 있으면 그 회차의 시간, 없으면 하루 시간.
    static func planHours(_ plan: RainbowEvent, on date: Date) -> Double {
        plan.session(on: date)?.hours ?? plan.hoursPerDay
    }

    /// 종일 한 알. 배경은 회색 달력, 할 일은 무지개 색 체크리스트.
    private func allDayChip(_ span: AllDaySpan) -> some View {
        let block = span.block
        let tint = allDayTint(block)
        let onThisDay = blocks.contains { $0 === block }
        return Button { onEditBlock(block) } label: {
            HStack(spacing: 5) {
                Image(systemName: span.looksLikeDayOff ? "sun.max" : (span.isBackground ? "calendar" : "checklist"))
                Text(span.label(on: date))
                    .lineLimit(1)
                if !span.isBackground {
                    Text("오늘 안에")
                        .opacity(0.7)
                }
            }
            .font(.body.weight(.medium))
            .foregroundStyle(span.isBackground ? Color.primary.opacity(0.75) : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tint.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // 자 위로 끌어 시각을 주는 것은 그날에 선 블록만 — 앞날에서 이어져 온 막대는 옮기지 않는다.
        .modifier(OptionalDraggableToken(token: onThisDay ? block.dragToken : nil))
        .contextMenu { AllDayKindMenu(block: block) }
        .pointingCursor()
        .help(span.isBackground
              ? String(localized: "그날의 배경 일정 — 할 일로 세지 않습니다. 우클릭해서 바꿀 수 있습니다")
              : String(localized: "시간을 차지하지 않는 종일 일정 — 눌러서 다듬기 · 자 위로 끌면 그 시각에 세움"))
    }

    // MARK: 쉬는 날

    /// **휴가·출장인 날에 회사가 서 있으면 묻는다.** 그대로 두면 없는 9시간이 남은 시간을 깎는다.
    /// 뺄 후보는 그날 선 고정 루틴 중 수면이 아닌 긴 것(3시간 이상). 한 번 '그대로 두기'를 고르면 그날은 다시 안 묻는다.
    @ViewBuilder
    private func dayOffAsk(_ spans: [AllDaySpan]) -> some View {
        if let off = spans.first(where: \.looksLikeDayOff), !keptDayOff.contains(dayOffKey) {
            let candidates = segments.filter { seg in
                guard !seg.isGhost, case .fixedRoutine(let name) = seg.source else { return false }
                guard !(routines.first { $0.name == name }?.isSleepRoutine ?? false) else { return false }
                return seg.logicalDuration >= 3
            }
            // 자정을 넘겨 둘로 그려진 것은 한 번만.
            let unique = candidates.reduce(into: [TimeSegment]()) { acc, seg in
                if !acc.contains(where: { $0.title == seg.title }) { acc.append(seg) }
            }
            if !unique.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max.fill")
                        .foregroundStyle(Color.orange)
                    Text("‘\(off.title)’인 날이에요. 이 날은 빼 둘까요?")
                        .font(.body)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    ForEach(unique) { seg in
                        Button("\(seg.title) 빼기") {
                            actions.delete(seg)
                        }
                        .buttonStyle(.bordered)
                        .help("이 날만 뺍니다. 루틴은 그대로이고, '숨긴 것'에서 되살릴 수 있습니다")
                    }
                    Button("그대로 두기") {
                        var kept = keptDayOff
                        kept.insert(dayOffKey)
                        keptDayOffRaw = Array(kept).sorted().suffix(200).joined(separator: "\n")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.08), in: .soft(Corner.chip))
                .transition(.disclose)
            }
        }
    }

    @AppStorage("dayOffKept") private var keptDayOffRaw = ""
    private var keptDayOff: Set<String> { Set(keptDayOffRaw.split(separator: "\n").map(String.init)) }
    private var dayOffKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// **숨긴 것 N개.** 뺀 루틴·끼니가 여기 모인다 — 눌러서 되살린다.
    ///
    /// 자 위에 유령으로 세워 두는 대신이다. 뺐는데 그 자리에 계속 서 있으면 안 지워진 것으로
    /// 읽히고, 하루 세 번인 끼니에서는 그 줄이 쌓인다. 되살릴 길은 잃지 않으면서 자 위에는
    /// 실제로 할 일만 남게 한다.
    /// 열을 얼마나 아껴 쓸지. 머리 오른쪽에 작게 — 설정에도 같은 것이 있다.
    private var columnModeMenu: some View {
        Menu {
            Picker("열 배치", selection: $columnMode.animation(Motion.squish)) {
                ForEach(ColumnMode.allCases) { m in
                    Label(m.label, systemImage: m.symbol).tag(m)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(columnMode.label, systemImage: columnMode.symbol)
                .font(.body)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("겹친 일정을 몇 열로 세울지")
    }

    @ViewBuilder
    private var hiddenChip: some View {
        let ghosts = restorableGhosts
        if !ghosts.isEmpty {
            Menu {
                ForEach(ghosts) { g in
                    Button { actions.restore(g) } label: {
                        Label("\(g.title) · \(formatHour(g.logicalStart))",
                              systemImage: "arrow.uturn.backward")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 10, weight: .bold))
                    Text("숨긴 것 \(ghosts.count)개")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .pointingCursor()
            .help(String(localized: "이 날 뺀 루틴·끼니 — 눌러서 되살리기"))
            .transition(.pop)
        }
    }

    // MARK: 하루

    /// **되살릴 만한 유령.** 뺀 루틴·끼니 가운데 **아직 안 지난** 것들만.
    ///
    /// 유령은 자 위에 안 선다 (→ `timeline(_:)`). 되살리기가 거기밖에 없어서 남겨 두었더니,
    /// 하루 세 번인 끼니를 거를 때마다 취소선 그어진 흐릿한 줄이 쌓여서 뺐는데 안 없어지는
    /// 것처럼 읽혔다. 지나간 자리는 되살려도 할 수 없는 일이라 아예 빼고, 남은 것만
    /// 하루 머리의 칩 뒤에 세운다.
    ///
    /// 자정을 넘겨 두 조각으로 그려지는 잠은 한 줄로만 센다 (→ `SegmentSource.key`).
    private var restorableGhosts: [TimeSegment] {
        let cal = Calendar.current
        guard cal.startOfDay(for: date) >= cal.startOfDay(for: Date()) else { return [] }
        let cutoff = isToday ? DayTimelineRow.hourOfDay(Date()) : 0
        var seen = Set<String>()
        return segments
            .filter { $0.isGhost && $0.logicalStart + $0.logicalDuration > cutoff }
            .sorted { $0.logicalStart < $1.logicalStart }
            .filter { seen.insert($0.source.key).inserted }
    }

    private func timeline(_ allSegs: [TimeSegment]) -> some View {
        // 유령은 자 위에 안 선다 — 하루 머리의 '숨긴 것' 칩 뒤로 간다 (→ restorableGhosts).
        // 아래 셈들은 원래도 유령을 빼고 했으므로(`!$0.isGhost`) 여기서 미리 걸러도 같다.
        let segs = allSegs.filter { !$0.isGhost }
        // 나란히 설 칸을 나누는 건 루틴·계획 블록뿐이다. 루틴 안 일정과 다른 일정 위에 겹친
        // 끼니는 칸을 따로 갖지 않고 오른쪽에 얹힌다 — 회사 9시간이 끼니 한 번 때문에 반쪽이 되지 않게.
        let laned = segs.filter { !$0.isNested && !$0.isGhost && !$0.isFlexible }
        // 나란히 세우는 판단은 **시각만 본다** — 화면에서 몇 pt 스치는 것은 겹친 것이 아니다.
        let lanes = Self.lanes(laned)
        // **오른쪽 자리(45%~)에 서는 것은 모두 한데 모아 칸을 나눈다.** 루틴 안 일정, 다른 일정 위에 얹힌 끼니,
        // 둘로 갈린 칸의 오른쪽 블록이 각자 다른 규칙으로 같은 자리에 섰더니, 13시 점심(끼니)과 회사와 겹친
        // '런치' 블록이 한 자리에 포개져 글자까지 겹쳤다.
        // 갈린 칸이 셋 이상이어도 같다 — 첫 칸만 왼쪽, 나머지는 모두 오른쪽 자리에서 저희끼리 나눈다.
        let rightSet = segs.filter { seg in
            isOverlay(seg, laned: laned) || lanes[seg.id].map { $0.count >= 2 && $0.index >= 1 } == true
        }
        // 회사 막대에 파고드는 것을 먼저 고르고, 남은 것끼리만 오른쪽을 나눈다 — 하나가 막대로 들어가면
        // 오른쪽에 남은 것은 폭을 다 쓴다.
        let digging = dugIn(rightSet, laned: laned, lanes: lanes)
        let dug = digging.dug
        let right = Self.pinnedLanes(rightSet.filter { !dug.contains($0.id) },
                                     pins: rightPins(rightSet))
        // 같은 id 의 조각이 둘일 수 있다(같은 일정이 겹쳐 그려질 때) — 앞선 자리를 쓴다.
        // uniqueKeysWithValues 는 키가 겹치면 앱을 죽인다(1.1.14 가 켜자마자 죽던 자리).
        let order = Dictionary(segs.sorted { $0.start < $1.start }.enumerated().map { ($1.id, $0) },
                               uniquingKeysWith: { first, _ in first })
        let conns = connectors(segs, laned: laned, lanes: lanes)

        return GeometryReader { geo in
            let trackWidth = max(40, geo.size.width - Self.gutter)
            ZStack(alignment: .topLeading) {
                hourGrid(width: geo.size.width)

                // **하루는 한 줄이다.** 알약과 알약 사이의 빈 시간은 앞 일정의 색에서 다음 일정의 색으로
                // 번지는 선으로 잇는다. 하루의 처음과 끝은 투명하게 스러진다.
                // 오늘이면 지금보다 위(이미 흘러간 빈 시간)는 흐리게 — 분마다 선이 내려간다.
                if isToday {
                    TimelineView(.everyMinute) { ctx in
                        connectorLayer(conns, trackWidth: trackWidth, now: DayTimelineRow.hourOfDay(ctx.date))
                    }
                } else {
                    connectorLayer(conns, trackWidth: trackWidth, now: nil)
                }

                // **이 시간 안.** 단단한 일정의 오른쪽 절반 — 끌면 그 안에 겹쳐 놓을 시간이 그려진다.
                // **모든 알약 아래**(z 0.5)에 깐다 — 얹힌 회의·끼니(z 2)는 물론, 회사와 겹쳐 오른쪽
                // 칸에 선 보통 블록(z 1)도 그대로 잡혀야 한다. 빈 자리를 끌 때만 이 판이 받는다.
                //
                // 둘로 갈린 칸(겹친 블록이 하나 있음)에서도 선다. 가르는 선이 45%로 같아서 모양이
                // 똑같다 (→ `frame(for:)`). 한때 혼자일 때만 세워서, 회사와 겹친 블록이 하나
                // 생기는 순간 회사 안에 그을 자리가 통째로 사라졌다.
                ForEach(segs.filter { host in
                    guard hostsNested(host) else { return false }
                    guard let lane = lanes[host.id] else { return true }
                    return lane.count == 1 || lane.index == 0
                }) { host in
                    if let hf = frame(for: host, lanes: lanes, laned: laned, trackWidth: trackWidth) {
                        let x = trackWidth * Self.nestSplit
                        nestSurface(host, rect: CGRect(x: x, y: hf.minY,
                                                       width: trackWidth - x, height: hf.height))
                            .zIndex(0.5)
                    }
                }

                // **세 줄로 겹친 곳** — 두 줄로 줄이자고 권한다. 그대로 두기로 한 곳은 보통 '겹침 N'으로.
                let crowds = crowdedSpans(segs, dug: dug)
                ForEach(crowds, id: \.key) { crowd in
                    if keptCrowds.contains(crowd.key) {
                        overlapBadge(crowd.items, trackWidth: trackWidth)
                            .zIndex(4)
                    } else {
                        crowdBadge(crowd, trackWidth: trackWidth)
                            .zIndex(4)
                    }
                }
                // 두 개 이상 겹친 묶음 — 오른쪽 위 '겹침 N'을 누르면 다 펼쳐 본다.
                ForEach(overlapClusters(segs).filter { cluster in
                    !crowds.contains { c in cluster.contains { $0.start < c.end && c.start < $0.end } }
                }, id: \.first!.id) { cluster in
                    overlapBadge(cluster, trackWidth: trackWidth)
                        .zIndex(4)
                }

                let checkDrops = checkDrops(segs, lanes: lanes, laned: laned, right: right,
                                            dug: dug, trackWidth: trackWidth)
                ForEach(segs) { seg in
                    if let frame = frame(for: seg, lanes: lanes, laned: laned, right: right,
                                         dug: dug, trackWidth: trackWidth) {
                        let i = order[seg.id] ?? 0
                        segmentView(seg, size: frame.size, dugIn: dug.contains(seg.id),
                                    labelDrop: digging.labelDrop[seg.id] ?? 0,
                                    checkDrop: checkDrops[seg.id] ?? 0,
                                    checkReach: checkReach(seg, frame: frame, lanes: lanes, laned: laned,
                                                           dug: dug, trackWidth: trackWidth),
                                    columns: digging.inside.contains(seg.id)
                                        ? columnChoice(seg, dug: dug, right: right) : nil)
                            .offset(x: Self.gutter + frame.minX + (seg.id == dragId ? dragPx : 0),
                                    y: frame.minY + (seg.id == dragId ? dragPy : 0))
                            .zIndex(seg.id == dragId ? 3 : (seg.isGhost ? 0 : (seg.isNested || seg.isFlexible || dug.contains(seg.id) ? 2 : 1)))
                            // 하루가 설 때 위에서부터 하나씩 톡톡 튀어 오른다.
                            .scaleEffect(drawn ? 1 : 0.92, anchor: .leading)
                            .opacity(drawn ? 1 : 0)
                            .animation(reduceMotion ? nil : Motion.squish.delay(Double(min(i, 16)) * 0.03), value: drawn)
                            // 끄는 알약은 dragPy 가 몰고, 놓고 나면 새 자리로 출렁이며 옮겨 앉는다.
                            .animation(seg.id == dragId ? nil : Motion.squish, value: frame)
                            .transition(.pop)
                            .landingBounce(landing.landed == seg.id)
                    }
                }
                .animation(Motion.squish, value: segs.map(\.id))
                // 새로 생긴 알약 하나가 그 자리에서 한 번 출렁인다 — 내가 여기 놓았다는 표시.
                .onChange(of: segs.map(\.id)) { _, ids in
                    guard landing.update(ids) else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { landing.clear() }
                }
                .onAppear { _ = landing.update(segs.map(\.id)) }
                // **연달아 채우기.** 하나 넣으면 빈 시간이 둘로 갈라지고 이름이 바뀐다.
                // 붙들어 둔 시각(→ reopenGapAt)을 품은 새 빈 시간을 찾아 판을 도로 연다.
                // 방금 닫힌 팝오버와 한 판에 겹치면 둘 다 안 뜨므로 한 박자 뒤에 연다.
                .onChange(of: segs.map(\.id)) { _, _ in
                    guard let at = reopenGapAt else { return }
                    reopenGapAt = nil
                    guard let next = conns.first(where: {
                        at >= $0.startHour - 1e-6 && at < $0.endHour - 1e-6 && $0.hours >= 0.25
                    }) else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { openGap = next.id }
                }

                if isToday { nowLine }

                // 끄는 알약이 내려앉을 시각 — 자 위에 미리 세워 둔다.
                if let dragHour, dragId != nil {
                    dropGuide(dragHour, trackWidth: trackWidth)
                }

                selectionLayer(trackWidth: trackWidth,
                               trackHeight: CGFloat(window.span) * Self.hourHeight)
            }
            .coordinateSpace(.named(Self.trackSpace))
        }
        .frame(height: CGFloat(window.span) * Self.hourHeight + Self.minRowHeight / 2)
        // 잡아 둔 시간은 Esc 로 놓는다.
        .onExitCommand { if selection != nil { selection = nil; moveOrigin = nil } }
        .contentShape(Rectangle())
        // 할 일 카드를 하루 위에 바로 떨어뜨린다 — 떨어뜨린 높이가 곧 시작 시각이다.
        // 끄는 동안 손이 어디에 있는지 알아야 그 빈 시간을 밝힐 수 있어서, 위치를 계속 알려 주는
        // 받는 자리(`DropDelegate`)를 쓴다.
        .onDrop(of: [.plainText], delegate: DayDropDelegate(
            canPlan: canPlan,
            targeted: $dropTargeted,
            location: $dropY,
            onDrop: { token, y in
                onDropBacklog(token, dropHour(atY: y, in: conns, token: token))
            }))
        .overlay {
            RoundedRectangle.soft(Corner.panel)
                .strokeBorder(Color.accentColor.opacity(0.5),
                              style: StrokeStyle(lineWidth: dropTargeted ? 1.5 : 0, dash: [6, 4]))
                .padding(-6)
                .allowsHitTesting(false)
        }
    }

    // MARK: 빈 시간

    /// 알약과 알약 사이를 잇는 선 한 토막.
    struct Connector: Identifiable {
        let id: String
        let top: CGFloat
        let bottom: CGFloat
        let from: Color
        let to: Color
        /// 빈 시간이 실제로 시작하는 시각 — 앞 일정이 끝나는 때.
        let startHour: Double
        /// 실제로 비어 있는 시간(h). 알약이 최소 키만큼 서서 화면의 길이와는 조금 다르다.
        let hours: Double
        /// 하루의 첫머리·끝머리 — 이어 줄 일정이 없는 쪽은 투명하게 스러진다.
        var fadesTop = false
        var fadesBottom = false

        var endHour: Double { startHour + hours }

        /// 빈 시간의 무게. 길이에 따라 선과 글씨가 달라진다.
        enum Size { case sliver, gap, open }
        var size: Size {
            if hours < 0.5 { return .sliver }     // 30분 미만 — 선만
            if hours < 2 { return .gap }          // 2시간 미만 — 선 + 옅은 글씨
            return .open                          // 2시간 이상 — 점선 + 또렷한 글씨: 쓸 수 있는 큰 자리
        }
    }

    /// **빈 시간을 훑어 그리는 중의 범위.**
    ///
    /// 붙잡은 곳(`anchor`)에서 지금 손이 있는 곳(`current`)까지 — 위로 올려 그어도 되게
    /// 두 시각을 그때그때 앞뒤로 세운다. 15분 격자에 붙이는 것은 손을 움직이는 쪽에서 한다.
    struct GapScrub {
        let gapId: String
        let anchor: Double
        var current: Double

        var start: Double { min(anchor, current) }
        var end: Double { max(anchor, current) }
        var hours: Double { end - start }
        /// 한 칸(15분)도 안 그었으면 그린 것으로 치지 않는다 — 그건 누른 것이다.
        var isDrawn: Bool { hours >= 0.25 - 1e-6 }
    }

    /// **단단한 일정 안을 훑어 그리는 중의 범위.** `GapScrub`과 같은 결인데 가두는 벽이 다르다 —
    /// 빈 시간의 양끝이 아니라 **그 일정의 머리와 발치**다. 회사 안의 회의는 회사 밖으로 못 나간다.
    struct NestScrub {
        /// 어느 일정 안인가 (`SegmentSource.key`).
        let hostKey: String
        let anchor: Double
        var current: Double

        var start: Double { min(anchor, current) }
        var end: Double { max(anchor, current) }
        var hours: Double { end - start }
        var isDrawn: Bool { hours >= 0.25 - 1e-6 }
    }

    /// **훑어 잡아 둔 시간.**
    ///
    /// 손을 떼는 즉시 편집창을 열어 버리면 그은 범위를 다시 볼 수가 없다. 그래서 그은 자리가
    /// 그대로 남고, 위·아래 끝을 끌어 시각을 다듬고, 가운데를 끌어 통째로 옮긴 다음
    /// 그때 무엇을 넣을지 고른다 — 캘린더에서 빈 칸을 훑어 일정을 잡는 것과 같은 결이다.
    struct GapSelection {
        let gapId: String
        /// 잡은 시간이 못 벗어나는 경계 — 하루의 처음과 끝 (→ `gapLow`). 앞뒤 일정 위로는 넘쳐도 된다.
        let low: Double
        let high: Double
        var start: Double
        var end: Double

        var hours: Double { max(0, end - start) }
        /// 가장 짧은 한 칸. 양끝이 이보다 가까워지지 않는다.
        static let minHours = 0.25
    }

    /// 등뼈 위에 서는 일정 사이의 빈자리를 찾는다.
    ///
    /// **등뼈 위에 그려지는 것과 같은 목록을 본다** (→ `frame(for:)`의 같은 규칙). 옆 칸으로
    /// 밀려난 겹친 일정과 루틴 위에 얹힌 일정만 빠진다 — 그것들은 이미 등뼈 위의 어떤 일정과
    /// 같은 시각에 있어 빈 시간이 아니다.
    ///
    /// ⚠️ 한때 칸 나누기 목록(`laned`)만 봤다가 **끼니를 빈 시간으로 셌다.** 시간이 유연한
    ///    일정은 칸을 나누지 않을 뿐(다른 일정 위에 얹힐 수 있어서) 혼자 서 있으면 등뼈 위에
    ///    그려진다. 07–08시 식사와 09시 회사 사이가 "빈 시간 2시간"으로 적혔던 까닭이다.
    private func connectors(_ segs: [TimeSegment], laned: [TimeSegment],
                            lanes: [String: Lane]) -> [Connector] {
        let spine = segs
            .filter { seg in
                guard !seg.isGhost, !seg.isNested else { return false }
                // 다른 일정 위에 겹친 유연한 일정(끼니)은 오른쪽에 얹혀 등뼈를 비켜선다.
                if seg.isFlexible,
                   laned.contains(where: { $0.start < seg.end - 1e-6 && seg.start < $0.end - 1e-6 }) {
                    return false
                }
                return (lanes[seg.id]?.index ?? 0) == 0
            }
            .compactMap { seg -> (top: CGFloat, bottom: CGFloat, seg: TimeSegment)? in
                guard let vis = window.clamp(seg.start, seg.end) else { return nil }
                let top = y(vis.start)
                return (top, top + max(Self.minRowHeight, y(vis.end) - y(vis.start) - 3), seg)
            }
            .sorted { $0.top < $1.top }

        let dayTop = y(window.start)
        let dayBottom = y(window.end)
        guard let first = spine.first else {
            return [Connector(id: "empty", top: dayTop, bottom: dayBottom,
                              from: .secondary, to: .secondary,
                              startHour: window.start, hours: window.span,
                              fadesTop: true, fadesBottom: true)]
        }

        var result: [Connector] = []
        // 하루의 첫머리 — 첫 일정 색이 위에서부터 차오른다.
        if first.top > dayTop + 2 {
            result.append(Connector(id: "head", top: dayTop, bottom: first.top,
                                    from: first.seg.color, to: first.seg.color,
                                    startHour: window.start,
                                    hours: max(0, first.seg.start - window.start), fadesTop: true))
        }
        var reach = first.bottom
        var reachColor = first.seg.color
        var reachHour = first.seg.end
        for item in spine.dropFirst() {
            if item.top > reach + 2 {
                result.append(Connector(id: "gap:\(item.seg.id)", top: reach, bottom: item.top,
                                        from: reachColor, to: item.seg.color,
                                        startHour: reachHour,
                                        hours: max(0, item.seg.start - reachHour)))
            }
            if item.bottom >= reach {
                reach = item.bottom
                reachColor = item.seg.color
            }
            reachHour = max(reachHour, item.seg.end)
        }
        // 하루의 끝머리 — 마지막 일정 색이 아래로 스러진다.
        if dayBottom > reach + 2 {
            result.append(Connector(id: "tail", top: reach, bottom: dayBottom,
                                    from: reachColor, to: reachColor,
                                    startHour: reachHour,
                                    hours: max(0, window.end - reachHour), fadesBottom: true))
        }
        return result
    }

    private func connectorLayer(_ conns: [Connector], trackWidth: CGFloat, now: Double?) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(conns) { c in
                connectorView(c, trackWidth: trackWidth, now: now)
            }
        }
        .animation(Motion.squish, value: conns.map(\.id))
    }

    /// 지금 끄는 손이 이 빈 시간 위에 있는가.
    private func isAimed(_ c: Connector) -> Bool {
        guard dropTargeted, let dropY else { return false }
        return dropY >= c.top && dropY <= c.bottom
    }

    /// 떨어뜨린 높이의 시각. 빈 시간 안에 놓았으면 그 빈 시간 밖으로 삐져나가지 않게 붙인다 —
    /// 앞 일정 끝에 걸쳐 놓아도 앞 일정과 겹치지 않는다.
    private func dropHour(atY y: CGFloat, in conns: [Connector], token: String? = nil) -> Double {
        let raw = hour(atY: y)
        // 무엇을 끌어왔는지 알면 그 길이로 자석을 건다 — 들어가는 빈 시간 **안에** 가둔다.
        if let token, let duration = duration(of: token),
           let snapped = magnetStart(proposed: raw, duration: duration, excluding: nil) {
            return snapped
        }
        guard let gap = conns.first(where: { y >= $0.top && y <= $0.bottom }), gap.hours > 0 else { return raw }
        return min(max(raw, (gap.startHour * 4).rounded(.up) / 4), max(gap.startHour, gap.endHour - 0.25))
    }

    // MARK: 자석

    /// 자석이 끌어당기는 거리. 이만큼 안에 들어오면 빈 시간의 앞머리·끝머리로 붙는다.
    private static let magnetReach = 0.34   // 약 20분

    /// 끌어 온 것의 길이. 할 일은 단계까지 합친 시간, 블록은 제 길이. 모르면 nil(자석 없음).
    private func duration(of token: String) -> Double? {
        if let c = candidates.first(where: { $0.token == token }) { return c.hours }
        if let b = PlanBlock.matching(dragToken: token, in: blocks) { return b.durationHours }
        if let p = plans.first(where: { Self.planToken($0) == token }) { return Self.planHours(p, on: date) }
        return nil
    }

    /// 하루에서 비어 있는 시간들 (시각 단위). 끄는 중인 알약은 뺀다 — 제자리가 빈 시간이 된다.
    private func freeIntervals(excluding dragged: TimeSegment?) -> [(start: Double, end: Double)] {
        let busy = segments
            .filter { !$0.isNested && !$0.isGhost && $0.id != dragged?.id }
            // 자정을 넘겨 둘로 나뉜 잠은 같은 출처라 둘 다 뺀다 (→ SegmentSource.key).
            .filter { dragged == nil || $0.source.key != dragged!.source.key }
            .map { ($0.start, $0.end) }
            .sorted { $0.0 < $1.0 }
        var free: [(start: Double, end: Double)] = []
        var cursor = window.start
        for (a, b) in busy {
            if a > cursor + 1e-6 { free.append((cursor, min(a, window.end))) }
            cursor = max(cursor, b)
        }
        if window.end > cursor + 1e-6 { free.append((cursor, window.end)) }
        return free
    }

    /// **자석 자리.**
    ///
    /// ① 놓으려는 자리를 품은 빈 시간에 이 길이가 들어가면 **그 안에 가둔다** — 한 시간 빈자리에
    ///    30분짜리를 놓으면 어디를 짚든 그 사이에 톡 들어가고, 뒤 일정 위로 넘치지 않는다.
    /// ② 그렇지 않으면 가까운(20분 안) 빈 시간의 앞머리나 끝머리로 붙는다.
    /// ③ 둘 다 아니면 자석은 없다 — 사람이 짚은 자리를 그대로 둔다.
    private func magnetStart(proposed: Double, duration: Double, excluding dragged: TimeSegment?) -> Double? {
        let gaps = freeIntervals(excluding: dragged)
        if let holding = gaps.first(where: { proposed >= $0.start - 1e-6 && proposed < $0.end }),
           holding.end - holding.start >= duration - 1e-6 {
            return fit(proposed, in: holding, duration: duration)
        }
        var best: (distance: Double, gap: (start: Double, end: Double), at: Double)?
        for gap in gaps where gap.end - gap.start >= duration - 1e-6 {
            for candidate in [gap.start, gap.end - duration] {
                let d = abs(candidate - proposed)
                guard d <= Self.magnetReach else { continue }
                if best == nil || d < best!.distance { best = (d, gap, candidate) }
            }
        }
        return best.map { fit($0.at, in: $0.gap, duration: duration) }
    }

    /// 15분 격자에 붙이되, 빈 시간 밖으로는 나가지 않게 가둔다.
    /// (앞 일정이 9:50에 끝나도 블록은 10:00에 서고, 뒤 일정 시작을 넘지 않는다.)
    private func fit(_ hour: Double, in gap: (start: Double, end: Double), duration: Double) -> Double {
        let low = (gap.start * 4).rounded(.up) / 4
        let high = ((gap.end - duration) * 4).rounded(.down) / 4
        let snapped = (hour * 4).rounded() / 4
        return min(max(snapped, low), max(low, high))
    }

    /// 빈 시간 한 토막.
    ///
    /// - 길이: 30분 미만은 가는 선만, 2시간 미만은 선과 옅은 글씨, 2시간 이상은 점선과 또렷한 글씨.
    /// - 지난 시간: 오늘이면 지금 선 위쪽은 흐리게 — 이미 흘러가 쓸 수 없는 빈 시간이다.
    /// - 누르면: 그 길이에 들어가는 할 일을 고르거나 새 블록을 그 시각에 세운다 (→ GapFillPopover).
    /// - 끄는 중: 할 일을 끌고 오면 빈 시간들이 밝아지고, 손 아래 빈 시간은 "여기 놓으면 14:00".
    @ViewBuilder
    private func connectorView(_ c: Connector, trackWidth: CGFloat, now: Double?) -> some View {
        let height = max(0, c.bottom - c.top)
        let tuck: CGFloat = 12
        let aimed = isAimed(c)
        let glowing = dropTargeted && c.hours >= 0.25
        let hovered = hoverGap == c.id
        let lineWidth: CGFloat = glowing || hovered ? 6 : (c.size == .sliver ? 3 : 4)
        let strength: Double = aimed ? 1 : (glowing || hovered ? 0.8 : (c.size == .sliver ? 0.4 : 0.55))
        // 지금 선이 이 토막의 어디쯤을 지나는가 (0 = 위끝, 1 = 아래끝). 오늘이 아니면 없다.
        let visualTopHour = window.start + Double(c.top / Self.hourHeight)
        let visualSpan = max(0.01, Double(height / Self.hourHeight))
        let pastFraction = now.map { min(1, max(0, ($0 - visualTopHour) / visualSpan)) }
        let isPast = (pastFraction ?? 0) >= 1
        let gradient = LinearGradient(
            stops: [
                .init(color: c.from.opacity(c.fadesTop ? 0 : strength), location: 0),
                .init(color: c.from.opacity(c.fadesTop ? strength * 0.45 : strength * 0.75), location: 0.25),
                .init(color: c.to.opacity(c.fadesBottom ? strength * 0.45 : strength * 0.75), location: 0.75),
                .init(color: c.to.opacity(c.fadesBottom ? 0 : strength), location: 1),
            ],
            startPoint: .top, endPoint: .bottom)
        let x = Self.gutter + Self.pillWidth / 2

        ZStack(alignment: .topLeading) {
            // 손이 겨냥한 빈 시간은 칸 전체가 옅게 물든다.
            if aimed {
                RoundedRectangle.soft(Corner.card)
                    .fill(Color.accentColor.opacity(0.08))
                    .overlay(RoundedRectangle.soft(Corner.card)
                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
                    .frame(width: trackWidth, height: max(20, height - 6))
                    .offset(x: Self.gutter - 4, y: c.top + 3)
                    .transition(.opacity)
            }

            // 훑어 그은 만큼이 밝아진다 — 몇 시부터 몇 시까지를 손이 그리는 동안 읽는다.
            if let sc = scrub, sc.gapId == c.id, sc.isDrawn {
                let top = y(sc.start)
                RoundedRectangle.soft(Corner.card)
                    .fill(Color.accentColor.opacity(0.16))
                    .overlay(RoundedRectangle.soft(Corner.card)
                        .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5))
                    .frame(width: trackWidth, height: max(8, y(sc.end) - top))
                    .offset(x: Self.gutter - 4, y: top)

                Text("\(formatHour(sc.start)) – \(formatHour(sc.end)) · \(formatDuration(sc.hours))")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .offset(x: Self.gutter + Self.pillWidth + 10,
                            y: top + max(0, y(sc.end) - top) / 2 - 9)
                    .contentTransition(.numericText())
            }

            Group {
                if c.size == .open && !glowing {
                    // 큰 빈자리는 점선 — 꽉 찬 선보다 '비어 있음'이 먼저 읽힌다.
                    Path { p in
                        p.move(to: CGPoint(x: lineWidth / 2, y: 0))
                        p.addLine(to: CGPoint(x: lineWidth / 2, y: height + tuck * 2))
                    }
                    .stroke(gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [0.1, 8]))
                } else {
                    Capsule().fill(gradient)
                }
            }
            .frame(width: lineWidth, height: height + tuck * 2)
            // 지난 부분은 흐리게.
            .mask {
                if let f = pastFraction {
                    let at = (CGFloat(f) * height + tuck) / (height + tuck * 2)
                    LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0),
                                           .init(color: .black.opacity(0.3), location: at),
                                           .init(color: .black, location: at),
                                           .init(color: .black, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                } else {
                    Rectangle()
                }
            }
            .shadow(color: aimed ? Color.accentColor.opacity(0.5) : .clear, radius: 6)
            .offset(x: x - lineWidth / 2, y: c.top - tuck)

            gapLabel(c, height: height, aimed: aimed, hovered: hovered, isPast: isPast)
        }
        .animation(Motion.squish, value: aimed)
        .animation(Motion.squish, value: glowing)
        .animation(Motion.squish, value: hovered)
        .allowsHitTesting(false)

        // 누르는 자리 — 빈 시간 전체. 선 아래 깔려 알약보다 뒤에 있다.
        //
        // 여기서 할 수 있는 일은 둘이다.
        //  - **누르면** 채우기 판이 열린다 (→ GapFillPopover).
        //  - **위아래로 훑으면** 그은 만큼이 밝아지고, 손을 떼면 그 시각·그 길이로 새 블록을 세운다.
        //    다섯 시간 빈자리에서 "두 시간만 떼어 쓰겠다"를 말하는 가장 짧은 길이다.
        //
        // ⚠️ **이미 흘러간 빈 시간도 막지 않는다.** 한때 `!isPast`로 걸어 두었는데,
        //    정작 할 일 카드를 끌어다 놓는 길(→ DayDropDelegate)은 지난 시각을 받고 있었다.
        //    같은 자리가 끌면 되고 누르면 안 되는 셈이었다. 무엇보다 지난 시간에 적는 일이
        //    실제로 있다 — 오전에 한 것을 점심에 적어 두고 그날의 계획에서 체크한다.
        //    지나간 자리는 흐리게 그려서 '계획'이 아니라는 것만 눈으로 말한다.
        if canPlan, c.hours >= 0.25, height >= 16 {
            Color.clear
                .frame(width: trackWidth, height: height)
                .contentShape(Rectangle())
                .offset(x: Self.gutter, y: c.top)
                .onHover { hoverGap = $0 ? c.id : (hoverGap == c.id ? nil : hoverGap) }
                .pointingCursor()
                .onTapGesture {
                    // 잡아 둔 시간이 있으면 먼저 놓는다 — 빈 자리를 누르는 건 '그만두기'다.
                    if selection != nil { selection = nil; moveOrigin = nil; return }
                    gapSearch = ""
                    openGap = c.id
                }
                // 할 일을 끌어다 놓는 길 말고도 — VoiceOver·음성 제어로는 빈 시간을 눌러 채우기 판을 연다.
                .accessibilityElement()
                .accessibilityLabel(Text(String(localized: "빈 시간 \(formatDuration(c.hours))")))
                .accessibilityValue(Text(verbatim: "\(formatHour(c.startHour)) – \(formatHour(c.startHour + c.hours))"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    gapSearch = ""
                    openGap = c.id
                }
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.trackSpace))
                        .onChanged { v in
                            let at = gapHour(v.location.y, in: c)
                            if scrub?.gapId == c.id {
                                if scrub?.current != at { Haptic.tick() }
                                scrub?.current = at
                            } else {
                                openGap = nil
                                selection = nil
                                scrub = GapScrub(gapId: c.id,
                                                 anchor: gapHour(v.startLocation.y, in: c),
                                                 current: at)
                            }
                        }
                        .onEnded { _ in
                            guard let s = scrub, s.gapId == c.id else { return }
                            scrub = nil
                            // 한 칸도 못 그었으면 훑은 게 아니라 누른 것이다 — 판을 연다.
                            guard s.isDrawn else { gapSearch = ""; openGap = c.id; return }
                            Haptic.snap()
                            // 편집창을 바로 열지 않는다. 그은 자리를 남겨 두고 양끝을 다듬게 한다.
                            gapSearch = ""
                            moveOrigin = nil
                            selection = GapSelection(gapId: c.id,
                                                     low: gapLow(c), high: gapHigh(c),
                                                     start: s.start, end: s.end)
                        }
                )
                .popover(isPresented: Binding(get: { openGap == c.id },
                                              set: { if !$0 { openGap = nil; reopenGapAt = nil } }),
                         arrowEdge: .trailing) {
                    GapFillPopover(startHour: max(c.startHour, window.start), hours: c.hours,
                                   candidates: candidates, search: $gapSearch,
                                   nowHour: now) { token, hour, length in
                        // 판은 닫지 않는다. 알약이 하나 서면 빈 시간이 갈라지므로, 그 **뒤쪽**을
                        // 품은 새 빈 시간에서 판을 도로 연다 (→ reopenGapAt).
                        openGap = nil
                        reopenGapAt = hour + (length ?? duration(of: token) ?? 0) + 1e-3
                        onFillGap(token, hour, length)
                    } onAddBlock: { hour, hours, title in
                        openGap = nil
                        reopenGapAt = nil
                        onAddBlock(hour, hours, title)
                    }
                }
        }
    }

    // MARK: 잡아 둔 시간

    private enum SelectionEdge { case top, bottom }

    /// 잡아 둔 시간 — 몸통, 양끝 손잡이, 그리고 무엇을 넣을지 고르는 판.
    @ViewBuilder
    private func selectionLayer(trackWidth: CGFloat, trackHeight: CGFloat) -> some View {
        if let sel = selection {
            let top = y(sel.start)
            let height = max(16, y(sel.end) - top)

            // 몸통 — 끌면 통째로 옮긴다.
            RoundedRectangle.soft(Corner.card)
                .fill(Color.accentColor.opacity(0.18))
                .overlay(RoundedRectangle.soft(Corner.card)
                    .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1.5))
                .frame(width: trackWidth, height: height)
                .offset(x: Self.gutter - 4, y: top)
                .hoverCursor(.openHand)
                .gesture(moveGesture(sel))
                .zIndex(18)

            Text("\(formatHour(sel.start)) – \(formatHour(sel.end)) · \(formatDuration(sel.hours))")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.accentColor)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
                .offset(x: Self.gutter + 6, y: top + max(0, height / 2 - 8))
                .allowsHitTesting(false)
                .zIndex(19)

            selectionHandle(sel, edge: .top, trackWidth: trackWidth, atY: top, span: height)
            selectionHandle(sel, edge: .bottom, trackWidth: trackWidth, atY: top + height, span: height)

            selectionPanel(top: top, trackHeight: trackHeight, trackWidth: trackWidth, sel: sel)
        }
    }

    /// 위·아래 끝의 손잡이. 잡는 자리는 보이는 것보다 넉넉하게 둔다 —
    /// 5pt 막대를 정확히 짚게 하면 늘리려다 몸통을 끌어 옮기게 된다.
    private func selectionHandle(_ sel: GapSelection, edge: SelectionEdge,
                                 trackWidth: CGFloat, atY: CGFloat, span: CGFloat) -> some View {
        // 15분짜리를 잡으면 칸이 12pt다. 손잡이 두 개가 넉넉하게 겹쳐 아래쪽 하나만 잡히던 것을,
        // 잡는 자리를 칸 절반으로 줄여 위·아래를 갈라 준다.
        let grab: CGFloat = min(11, max(4, span / 2))
        return Capsule()
            .fill(Color.accentColor)
            .frame(width: 42, height: 5)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .frame(width: trackWidth, height: grab * 2)
            .contentShape(Rectangle())
            .offset(x: Self.gutter - 4, y: atY - grab)
            .hoverCursor(.resizeUpDown)
            .gesture(edgeGesture(sel, edge: edge))
            .zIndex(19)
    }

    /// 무엇을 넣을지 고르는 판. **팝오버가 아니라 시간표 위에 얹은 카드다** —
    /// 팝오버였다면 손잡이를 짚는 첫 클릭이 판을 닫는 데 쓰여 양끝을 못 끈다.
    private func selectionPanel(top: CGFloat, trackHeight: CGFloat,
                                trackWidth: CGFloat, sel: GapSelection) -> some View {
        // 알약 오른쪽에 세우되, 오른쪽 판을 덮을 만큼 넘치면 왼쪽으로 당긴다.
        let width: CGFloat = 300
        let x = min(Self.gutter + Self.pillWidth + 14, max(0, trackWidth + Self.gutter - width))
        return GapFillPopover(
            startHour: sel.start, hours: sel.hours,
            candidates: candidates, search: $gapSearch,
            adjustable: false,
            onPick: { token, hour, length in
                selection = nil
                onFillGap(token, hour, length)
            },
            onAddBlock: { hour, hours, title in
                selection = nil
                onDrawBlock(hour, hours, title)
            },
            onCancel: { selection = nil })
        .floatingBackdrop(in: RoundedRectangle.soft(Corner.panel))
        .overlay(RoundedRectangle.soft(Corner.panel)
            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        // 판이 하루 밖으로 흘러내리지 않게 위아래로 가둔다.
        .offset(x: x, y: min(max(0, top - 8), max(0, trackHeight - 340)))
        .zIndex(30)
    }

    /// 한쪽 끝을 끈다. 반대쪽 끝은 그 자리에 있고, 둘은 15분보다 가까워지지 않는다.
    private func edgeGesture(_ sel: GapSelection, edge: SelectionEdge) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.trackSpace))
            .onChanged { v in
                guard var s = selection, s.gapId == sel.gapId else { return }
                let at = min(max(trackHour(v.location.y), s.low), s.high)
                switch edge {
                case .top:    s.start = min(at, s.end - GapSelection.minHours)
                case .bottom: s.end = max(at, s.start + GapSelection.minHours)
                }
                guard s.start != selection?.start || s.end != selection?.end else { return }
                Haptic.tick()
                selection = s
            }
            .onEnded { _ in Haptic.snap() }
    }

    /// 몸통을 끌어 통째로 옮긴다. 길이는 그대로, 하루 밖으로는 안 나간다.
    private func moveGesture(_ sel: GapSelection) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.trackSpace))
            .onChanged { v in
                guard var s = selection, s.gapId == sel.gapId else { return }
                let origin = moveOrigin ?? s.start
                if moveOrigin == nil { moveOrigin = s.start }
                let delta = (Double(v.translation.height / Self.hourHeight) * 4).rounded() / 4
                let span = s.hours
                let start = min(max(origin + delta, s.low), max(s.low, s.high - span))
                guard start != s.start else { return }
                Haptic.tick()
                s.start = start
                s.end = start + span
                selection = s
            }
            .onEnded { _ in moveOrigin = nil; Haptic.snap() }
    }

    /// 잡은 시간이 움직일 수 있는 끝 — **하루의 처음과 끝**이다 (15분 격자).
    ///
    /// ⚠️ 한때 그 너머 첫 단단한 일정(고정 루틴·계획 블록)에서 멈췄다. 앞뒤 일정 위로 넘치지
    ///    않게 하려던 것인데, 21:00 운동이 있는 날 20:00–22:00 코칭을 잡으려면 손잡이가 21:00에서
    ///    걸려 더 내려가지 않았다. 일정은 실제로 겹친다 — 겹쳐 세우면 칸 나누기가 나란히 세운다
    ///    (→ `frame(for:)`). 잡는 손을 막을 까닭이 없다.
    private func gapLow(_ c: Connector) -> Double {
        (window.start * 4).rounded(.up) / 4
    }
    private func gapHigh(_ c: Connector) -> Double {
        (window.end * 4).rounded(.down) / 4
    }

    /// 하루 시간표의 자 위 높이 → 시각. 15분 격자에 붙이고, 하루 밖으로는 못 나간다.
    private func gapHour(_ y: CGFloat, in c: Connector) -> Double {
        let low = gapLow(c), high = gapHigh(c)
        return min(max(trackHour(y), low), max(low, high))
    }

    /// 하루 시간표의 자 위 높이 → 15분 격자에 붙인 시각.
    private func trackHour(_ y: CGFloat) -> Double {
        let raw = window.start + Double(y / Self.hourHeight)
        return (raw * 4).rounded() / 4
    }

    @ViewBuilder
    private func gapLabel(_ c: Connector, height: CGFloat, aimed: Bool, hovered: Bool, isPast: Bool) -> some View {
        let scrubbing = scrub?.gapId == c.id && scrub?.isDrawn == true
        let showsLabel = !scrubbing && (aimed || (c.size != .sliver && height >= 30) || (hovered && height >= 20))
        if showsLabel {
            let text: String = {
                if aimed, let dropY {
                    return String(localized: "여기 놓으면 \(formatHour(dropHourPreview(atY: dropY, gap: c)))")
                }
                if hovered { return String(localized: "빈 시간 \(formatDuration(c.hours)) · 눌러서 채우기") }
                return String(localized: "빈 시간 \(formatDuration(c.hours))")
            }()
            Text(text)
                .font(.system(size: 10.5, weight: aimed || c.size == .open ? .semibold : .medium))
                .foregroundStyle(aimed || hovered ? Color.accentColor : (c.size == .open ? Color.secondary : Color(nsColor: .tertiaryLabelColor)))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, aimed || hovered ? 7 : 0)
                .padding(.vertical, aimed || hovered ? 2 : 0)
                .background(Color.accentColor.opacity(aimed || hovered ? 0.12 : 0), in: Capsule())
                // 지나간 자리는 흐리다. 다만 손이 그 위에 올라와 있으면 또렷하게 —
                // 채울 수 있는 자리라고 말해 놓고 글씨가 흐리면 누를 수 있는 줄 모른다.
                .opacity(isPast && !aimed && !hovered ? 0.45 : 1)
                .offset(x: Self.gutter + Self.pillWidth + 10,
                        y: aimed ? max(c.top, min(c.bottom - 18, (dropY ?? 0) - 9)) : c.top + height / 2 - 8)
                .contentTransition(.numericText())
                .transition(.opacity)
        }
    }

    private func dropHourPreview(atY y: CGFloat, gap: Connector) -> Double {
        let raw = hour(atY: y)
        // 끄는 동안에는 무엇을 끄는지 모른다 — 앞머리 자석만 미리 보여 준다.
        let head = (gap.startHour * 4).rounded(.up) / 4
        if abs(raw - head) <= Self.magnetReach { return head }
        return min(max(raw, head), max(gap.startHour, gap.endHour - 0.25))
    }

    /// 정시마다 아주 옅은 선, 3시간마다 시각 글씨를 조금 더 또렷하게.
    private func hourGrid(width: CGFloat) -> some View {
        let lo = Int(window.start.rounded(.up)), hi = Int(window.end.rounded(.down))
        return ZStack(alignment: .topLeading) {
            ForEach(Array(stride(from: lo, through: hi, by: 1)), id: \.self) { h in
                HStack(spacing: 8) {
                    Text(formatHour(Double(h)))
                        .font(.system(size: 10, weight: h % 3 == 0 ? .semibold : .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(h % 3 == 0 ? .secondary : .tertiary)
                        .frame(width: Self.gutter - 10, alignment: .trailing)
                    Rectangle()
                        .fill(Color.secondary.opacity(0.07))
                        .frame(height: 1)
                        .padding(.leading, Self.pillWidth + 8)
                }
                .offset(y: y(Double(h)) - 6)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// 지금 — 오늘이면 붉은 선 하나와 둥근 시각 알약. 하루 어디까지 왔는지가 이 한 줄로 읽힌다.
    private var nowLine: some View {
        TimelineView(.everyMinute) { ctx in
            let h = DayTimelineRow.hourOfDay(ctx.date)
            ZStack(alignment: .topLeading) {
                if h >= window.start, h <= window.end {
                    HStack(spacing: 0) {
                        Text(formatHour(h))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            // 시각 칸이 좁아도 "14:35"가 두 줄로 꺾이지 않게 — 넘치면 왼쪽으로 삐져나간다.
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.red, in: Capsule())
                            .shadow(color: .red.opacity(0.3), radius: 3, y: 1)
                            .frame(width: Self.gutter - 4, alignment: .trailing)
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(Color.surface, lineWidth: 2))
                            .padding(.leading, Self.pillWidth / 2 - 2)
                        Capsule()
                            .fill(Color.red.opacity(0.7))
                            .frame(height: 2)
                    }
                    .offset(y: y(h) - 7)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .zIndex(4)
    }

    /// **놓일 자리.** 끄는 동안 시각 칸에 그 시각이 서고, 자 위로 선 하나가 지난다.
    ///
    /// 알약 옆 글씨만으로는 부족하다 — 좁은 칸에서는 글씨가 아예 안 서고, 서더라도 알약과 함께
    /// 움직여서 **눈금에 대어 볼** 기준이 없다. 시각 칸(왼쪽 자)에 세우면 몇 시인지가 위아래
    /// 정시 글씨 사이에서 바로 읽히고, 가로선은 그 시각이 어느 일정 사이에 끼는지를 보여 준다.
    private func dropGuide(_ hour: Double, trackWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text(formatHour(hour))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                // 시각 칸이 좁아도 "14:15"가 두 줄로 꺾이지 않게 — 넘치면 왼쪽으로 삐져나간다.
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: Capsule())
                .shadow(color: .accentColor.opacity(0.35), radius: 3, y: 1)
                .contentTransition(.numericText())
                .frame(width: Self.gutter - 4, alignment: .trailing)
            Rectangle()
                .fill(Color.accentColor.opacity(0.55))
                .frame(width: trackWidth, height: 1.5)
        }
        .offset(y: y(hour) - 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .transition(.opacity)
        .zIndex(5)
    }

    // MARK: 한 구간

    /// 알약 속 그림. 루틴은 저마다 고른 아이콘, 계획 블록도 아이콘(→ PlanBlock.symbol).
    ///
    /// 한때 계획 블록은 제목 첫 글자였다 — "밥먹기"는 "밥". 글자 하나로는 무엇인지보다
    /// 몇 칸인지가 먼저 읽혔고, 같은 글자로 시작하는 일이 둘이면 구분도 안 됐다.
    private func glyph(for seg: TimeSegment) -> (symbol: String?, letter: String) {
        let letter = seg.title.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "•"
        switch seg.source {
        case .fixedRoutine(let name):
            let r = routines.first { $0.name == name } ?? hiddenRoutines.first { $0.name == name }
            return (r?.iconName, letter)
        case .quotaSession(let name, _):
            return (quotaRoutines.first { $0.name == name }?.iconName, letter)
        case .planBlock(let blk):
            return (blk.symbol, letter)
        case .none:
            return (nil, letter)
        }
    }

    private func planBlock(_ seg: TimeSegment) -> PlanBlock? {
        if case .planBlock(let blk) = seg.source { return blk }
        return nil
    }

    @ViewBuilder
    /// - Parameter labelDrop: 머리 글씨를 이만큼 내린다. 회사 시작에 파고든 일정이 있으면 회사 글씨는 그 아래로 (→ `dugIn`).
    /// - Parameter columns: 회사 같은 일정 안에 들어 있으면 (지금 열, 고를 수 있는 열 수) — 우클릭에 'N열로 옮기기'가 선다.
    /// - Parameter checkDrop: 오른쪽 동그라미를 이만큼 내린다. 바로 위 일정의 동그라미와 포개지면 (→ `checkDrops`).
    /// - Parameter checkReach: 동그라미를 이만큼 오른쪽으로 내보낸다 — 오른쪽 절반을 비워 둔 긴 일정도 동그라미는 자 끝에 (→ `checkReach`).
    private func segmentView(_ seg: TimeSegment, size: CGSize, dugIn: Bool = false,
                             labelDrop: CGFloat = 0, checkDrop: CGFloat = 0, checkReach: CGFloat = 0,
                             columns: (current: Int, count: Int)? = nil) -> some View {
        let dragging = seg.id == dragId
        let hovering = hoverId == seg.id
        let block = planBlock(seg)
        let status = block?.reviewStatus
        let done = status == .done
        // 넓으면 알약 + 시각·제목 + 동그라미, 좁으면 알약 + 제목, 아주 좁으면 알약만.
        let showsText = size.width >= Self.pillWidth + 44
        let showsCheck = block != nil && !seg.isGhost && Self.showsCheck(width: size.width)
        // 끝 시각이 지났는데 안 찍었다 — 동그라미 옆에서 끝냈는지 묻는다.
        let asks = showsCheck && isOverdue(seg) && size.width + checkReach >= Self.pillWidth + 220
        // 동그라미가 바깥(비워 둔 오른쪽 절반)에 서면 글씨는 제 폭을 다 쓴다.
        let checkRoom: CGFloat = checkReach > 0 ? 4 : (asks ? 130 : (showsCheck ? 30 : 4))
        // **다 지나간 일정은 흐리게** — 알약까지 빛을 빼야 '이미 지나간 것'이 한눈에 갈린다.
        // 글씨만 옅어지던 때는 색 알약이 그대로 또렷해서 지난 것과 남은 것이 한 무게로 읽혔다.
        // 가리키거나 끄는 동안에는 또렷하게. 끝냈나요?·동그라미는 흐리지 않는다 — 아직 할 일이 남았다.
        let faded = hasEnded(seg) && !hovering && !dragging

        ZStack(alignment: .topTrailing) {
            HStack(alignment: .top, spacing: 10) {
                pill(seg, height: size.height, dragging: dragging, hovering: hovering, done: done)
                    .saturation(faded ? 0.25 : 1)
                    .opacity(faded ? 0.45 : 1)
                    // 회사 막대에 파고든 것은 바탕색 고리를 둘러 막대를 끊는다 — 그 시간만큼 회사를 비우고
                    // 이것을 하는 중이라는 모양. 고리가 없으면 두 알약이 한 덩어리로 뭉개진다.
                    .background {
                        if dugIn {
                            Capsule(style: .continuous)
                                .fill(Color.surface)
                                .padding(-3)
                        }
                    }

                if showsText {
                    let title = Text(seg.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .strikethrough(done || seg.isGhost, color: .secondary)
                        .foregroundStyle(done || seg.isGhost ? .secondary : .primary)
                    // 끄는 동안에는 **놓일 시각**을 적는다. 알약은 내려가는데 글씨는 그대로면
                    // 둘 중 하나는 거짓말이고, 사람은 놓아 보는 쪽으로 확인하게 된다.
                    let moving = dragging ? dragHour : nil
                    // 글씨가 설 폭에 맞춰 시각을 줄인다 — '07:00–08:00 · 1h' → '07:00–08:00' → '07:00'.
                    // 한때 폭이 모자라면 시각을 통째로 뺐다. 회사 옆 오른쪽 칸의 일정들은 제목만 남아
                    // 몇 시 일인지 알 수 없었다.
                    let textRoom = size.width - Self.pillWidth - 10 - checkRoom
                    let when = Text(timeRange(seg, start: moving, room: textRoom))
                        .font(.system(size: 10.5, weight: moving != nil ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(moving != nil ? Color.accentColor : .secondary)

                    Group {
                        // 시각 아래 제목 — 두 줄은 30pt면 들어간다(40분 일정부터). 한때 38pt를 기준으로 삼아
                        // 50분 일정이 '제목 · 시각' 한 줄로 서서 이웃 줄들과 읽는 차례가 달랐다.
                        // 그보다 낮은 줄(30분 안팎)만 한 줄에 나란히 — 그때도 시각이 먼저다.
                        if size.height >= 30 {
                            VStack(alignment: .leading, spacing: 1) {
                                when.lineLimit(1)
                                title.lineLimit(size.height >= 62 ? 2 : 1)
                            }
                            .padding(.top, size.height >= 38 ? 3 : 0)
                        } else {
                            HStack(spacing: 6) {
                                when.lineLimit(1).fixedSize()
                                title.lineLimit(1)
                            }
                            .frame(height: max(Self.minRowHeight, size.height), alignment: .center)
                        }
                    }
                    .contentTransition(.numericText())
                    .padding(.top, labelDrop)
                    .opacity(faded ? 0.5 : 1)
                    .padding(.trailing, checkRoom)
                }
                Spacer(minLength: 0)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(alignment: .topLeading) {
                // 가리키면 줄 전체가 그 색으로 옅게 물든다 — 무엇을 잡으려는지가 손끝에서 읽힌다.
                // 알약과 **같은 키**로 물든다. 키를 줄여 두었더니 긴 잠(8시간)에서는 머리만 물들어
                // 알약이 칠 밖으로 삐져나와 보였다.
                RoundedRectangle.soft(Corner.card)
                    .fill(seg.color.opacity(hovering || dragging ? 0.09 : 0))
                    .frame(height: max(Self.minRowHeight, size.height) + 8)
                    .padding(.leading, -5)
                    .offset(y: -4)
            }
            .contentShape(Rectangle())
            .onHover { hoverId = $0 ? seg.id : (hoverId == seg.id ? nil : hoverId) }
            .grabCursor(enabled: !seg.isGhost)
            // 누르기와 끌기를 한 제스처가 맡는다 (→ DayTimelineRow.segmentView 와 같은 까닭).
            // 동그라미 단추는 이 제스처 **밖**에 둔다 — 안에 두면 눌러도 편집 창이 열린다.
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { v in
                        guard !seg.isGhost, moved(v.translation) else { return }
                        dragId = seg.id
                        // 끄는 동안에는 시간표 판이 이웃 판들 위로 올라간다 — 손을 따라 나간 알약이
                        // 옆·아래 판에 **반쯤 가려 끼는** 것을 막는다. 계획 블록만이 아니라
                        // 루틴·끼니를 끌 때도 마찬가지다.
                        zones?.isDragging = true
                        NSCursor.closedHand.set()
                        // 계획 블록은 시간표 밖으로도 끌려 나간다. 받는 판 위면 자석은 끄고 손을 그대로 따른다.
                        if block != nil, let zones {
                            dragPx = v.translation.width
                            let zone = zones.zone(at: v.location)
                            if zones.hovering != zone {
                                withAnimation(Motion.squish) { zones.hovering = zone }
                                if zone != nil { Haptic.tick() }
                            }
                            if zone != nil {
                                dragHour = nil
                                dragPy = v.translation.height
                                return
                            }
                        }
                        // **자석.** 빈 시간의 앞머리·끝머리 가까이 오면 알약이 그 자리로 톡 빨려 들어간다.
                        //
                        // 자석이 안 걸려도 **15분 격자에는 언제나 붙는다.** 손을 그대로 따라가게 두면
                        // 알약은 14:07에 떠 있는데 놓는 순간 14:15로 반올림되어, 원하는 시각에 세우려면
                        // 놓아 보고 다시 끄는 일을 몇 번씩 되풀이하게 된다. 끄는 내내 **놓일 자리에**
                        // 서 있게 하고, 한 칸 옮겨 갈 때마다 손끝에 딸깍 한 번.
                        let proposed = seg.logicalStart + Double(v.translation.height / Self.hourHeight)
                        let aimed = magnetStart(proposed: proposed, duration: seg.logicalDuration,
                                                excluding: seg) ?? proposed
                        // 보이는 창 밖으로는 못 나간다. 수면을 숨겨 하루가 6~23시만 그려져 있을 때
                        // 알약이 자 위쪽으로 미끄러져 나가면, 어디에 놓이는지는 고사하고 무엇을 끌고
                        // 있는지도 안 보인다. (할 일을 떨어뜨릴 때와 같은 자 → hour(atY:))
                        let landing = min(max(SegmentActions.landingHour(seg, deltaHours: aimed - seg.logicalStart),
                                              window.start), window.end)
                        guard dragHour != landing else { return }
                        Haptic.snap()
                        withAnimation(Motion.squish) {
                            dragHour = landing
                            dragPy = CGFloat(landing - seg.logicalStart) * Self.hourHeight
                        }
                    }
                    .onEnded { v in
                        let snapped = dragHour
                        let zone = block != nil ? zones?.zone(at: v.location) : nil
                        defer {
                            withAnimation(Motion.squish) {
                                dragId = nil
                                dragPy = 0
                                dragPx = 0
                            }
                            dragHour = nil
                            zones?.isDragging = false
                            zones?.hovering = nil
                        }
                        guard !seg.isGhost else { return }
                        guard moved(v.translation) else {
                            // **아이콘을 눌렀으면 아이콘을 바꾼다.** 끌기는 알약 어디서든 그대로 되고,
                            // 누르기만 아이콘 자리에서 다르게 받는다. (단추를 따로 얹으면 그 자리에서
                            // 끌기가 시작되지 못한다 — 알약이 가장 자연스러운 손잡이다.)
                            if let block,
                               glyphFrames.frames[seg.id]?.insetBy(dx: -3, dy: -3).contains(v.startLocation) == true {
                                Haptic.tick()
                                withAnimation(Motion.squish) {
                                    block.shuffleSymbol()
                                    try? context.save()
                                }
                                return
                            }
                            edit(seg)
                            return
                        }
                        if let zone, let block {
                            switch zone {
                            case .backlog: onReturnToBacklog(block)
                            case .plan: onClearTime(block)
                            }
                            return
                        }
                        let delta = snapped.map { $0 - seg.logicalStart }
                            ?? Double(v.translation.height / Self.hourHeight)
                        actions.move(seg, deltaHours: delta)
                    }
            )
            // **VoiceOver·음성 제어로도 한 칸을 다 다룬다.** 누르기·끌기를 한 제스처가 맡아서
            // 그대로는 이름도 누를 길도 없었다. 누르면 편집기, 지우기·되살리기는 동작으로.
            // 시각을 옮기는 것은 편집기에서 한다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: seg.title))
            .accessibilityValue(done ? Text(verbatim: timeRange(seg) + ", ") + Text("끝냄") : Text(verbatim: timeRange(seg)))
            .accessibilityAddTraits(seg.isGhost ? [] : .isButton)
            .accessibilityAction { edit(seg) }
            .accessibilityActions {
                if seg.isGhost {
                    Button(seg.restoreLabel) { actions.restore(seg) }
                } else {
                    Button(seg.deleteLabel(on: day, isToday: isToday), role: .destructive) { actions.delete(seg) }
                }
            }

            if showsCheck, let block {
                HStack(spacing: 6) {
                    if asks {
                        overdueAsk(block)
                            .transition(.pop)
                    }
                    checkButton(block, color: seg.color)
                }
                .padding(.top, Self.checkTop(height: size.height) + checkDrop)
                .padding(.trailing, 2)
                .offset(x: checkReach)
                .animation(Motion.squish, value: asks)
            }
        }
        // 받는 판 위에 올라가면 알약이 작게 오므라든다 — 여기 놓으면 시간표에서 빠진다는 뜻.
        .scaleEffect(dragging ? (zones?.hovering != nil ? 0.85 : 1.03) : 1, anchor: .leading)
        .opacity(dragging && zones?.hovering != nil ? 0.9 : 1)
        .animation(Motion.squish, value: dragging)
        .animation(Motion.hover, value: hovering)
        .contextMenu {
            if seg.isGhost {
                Button { actions.restore(seg) } label: {
                    Label(seg.restoreLabel, systemImage: "arrow.uturn.backward")
                }
            } else {
                Button { edit(seg) } label: {
                    Label(seg.editLabel, systemImage: "pencil")
                }
                // 회사 안에 든 일정 — 막대 위(1열)에 둘지, 오른쪽(2열)에 둘지 손으로 고른다 (→ ColumnPin).
                if let columns {
                    Divider()
                    ForEach(1...columns.count, id: \.self) { col in
                        if col != columns.current {
                            Button { setColumn(seg, col) } label: {
                                if col == 1 {
                                    Label("1열로 옮기기 (\(hostTitle(of: seg) ?? "") 안에)", systemImage: "rectangle.lefthalf.inset.filled")
                                } else {
                                    Label("\(col)열로 옮기기", systemImage: col == 2 ? "rectangle.center.inset.filled"
                                                                                 : "rectangle.righthalf.inset.filled")
                                }
                            }
                        }
                    }
                    if ColumnPin.load(columnPinsRaw)[ColumnPin.key(seg, on: date)] != nil {
                        Button { setColumn(seg, nil) } label: {
                            Label("열을 앱에 맡기기", systemImage: "arrow.uturn.backward")
                        }
                    }
                    Divider()
                }
                if case .fixedRoutine(let name) = seg.source,
                   let r = routines.first(where: { $0.name == name }) {
                    Button { onEditRoutineSchedule(r) } label: {
                        Label("요일·시각 수정…", systemImage: "calendar.badge.clock")
                    }
                }
                // 끼니 — 그날 옮긴 시각을 매일의 기본으로 (→ SegmentActions.makeDailyDefault).
                if case .quotaSession = seg.source {
                    Button { actions.makeDailyDefault(seg) } label: {
                        Label("이 시각을 매일 기본으로 (\(formatHour(seg.logicalStart)))", systemImage: "calendar.day.timeline.left")
                    }
                }
                // 확보된 시간 안에 회의 하나를 얹는다. 띠 위의 `+`와 같은 자리로 간다 —
                // 손이 올라가야 보이는 단추 하나만 두면 못 찾는 사람이 생긴다.
                if hostsNested(seg) {
                    Button {
                        let (start, hours) = nestSuggestion(seg)
                        onAddWithinRoutine(start, hours)
                    } label: {
                        Label("이 시간 안에 일정 추가… (회의 등)", systemImage: "rectangle.inset.filled")
                    }
                }
                Divider()
                if let target = actions.timerTarget(seg) {
                    TimerMenuItems(token: target.token, title: target.title, hours: target.hours,
                                   iconName: target.iconName,
                                   colorName: target.colorName ?? seg.rainbowColorName(in: todoLoad),
                                   scheduledStart: seg.scheduledStart(on: date))
                    Divider()
                }
                Button(role: .destructive) { actions.delete(seg) } label: {
                    Label(seg.deleteLabel(on: day, isToday: isToday), systemImage: "trash")
                }
            }
        }
        // 무엇을 할 수 있는지는 띠마다 다르다. 루틴은 **오늘만 삭제**가 우클릭에 들어 있어서,
        // "더 보기"라고만 적어 두면 거기 있는 줄 모른다. 긴 일정은 오른쪽 절반이 '이 시간 안'이다.
        .help(helpText(seg))
    }

    /// **알약.** 길이가 곧 걸리는 시간이고, 색과 그림이 곧 무엇인지다.
    @ViewBuilder
    private func pill(_ seg: TimeSegment, height: CGFloat, dragging: Bool, hovering: Bool, done: Bool) -> some View {
        let g = glyph(for: seg)
        // 낮은 알약에서는 그림도 따라 작아진다.
        let glyphSize: CGFloat = height < 30 ? 11 : 14
        let shape = Capsule(style: .continuous)
        ZStack(alignment: .top) {
            if seg.isGhost {
                shape.fill(seg.color.opacity(0.06))
                shape.strokeBorder(seg.color.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            } else if seg.isFlexible {
                // 시간이 유연한 끼니는 옅게 채우고 점선 — 옮겨도 된다는 뜻이 모양에 있다.
                shape.fill(Color.surface)
                shape.fill(seg.color.opacity(0.3))
                shape.strokeBorder(seg.color.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5]))
            } else if seg.isNested {
                // 루틴 시간 **안**의 일정(회의 등)은 흰 링을 두른다 — 자기 시간을 새로 쓴 것이
                // 아니라 이미 확보된 시간 위에 얹힌 것이라는 뜻. (주간 시간축과 같은 표시)
                //
                // 점선은 안 쓴다. 점선은 이미 **끼니**의 말이고(시간이 유연하다), 회의는 오히려
                // 시각이 못 박힌 쪽이다. 두 가지가 같은 모양이면 모양이 아무 말도 안 하게 된다.
                shape.fill(Color.surface)
                shape.fill(seg.color.gradient)
                    .opacity(done ? 0.55 : 1)
                shape.strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
            } else {
                // ⚠️ **바탕을 먼저 깔고** 색을 얹는다. 색만 옅게 칠하면 알약 **뒤로 지나는
                //    잇는 선이 비쳐** 머리와 발치에 세로줄이 생긴다 (선은 알약 한가운데를
                //    지나고 양끝 12pt가 알약 속으로 파묻힌다 → `connectorView`의 `tuck`).
                //    끼니는 `Color.surface` 바탕이 있어 안 비쳤고 루틴(0.85)과 끝낸 일(0.55)만
                //    비쳐서, 같은 자 위의 알약들이 서로 다른 물건처럼 보였다.
                //    옅기는 **색의 무게**를 정하는 값이지 뒤를 비추라는 뜻이 아니다.
                shape.fill(Color.surface)
                shape.fill(seg.color.gradient)
                    .opacity(done ? 0.55 : (seg.isRoutine ? 0.85 : 1))
            }

            Group {
                if let symbol = g.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: glyphSize, weight: .semibold))
                        .symbolEffect(.bounce, value: done)
                } else {
                    Text(g.letter)
                        .font(.system(size: glyphSize, weight: .heavy, design: .rounded))
                        .scaleEffect(done ? 0.9 : 1)
                }
            }
            .foregroundStyle(seg.isGhost || seg.isFlexible ? seg.color : .white)
            .frame(width: Self.pillWidth, height: min(Self.pillWidth, max(Self.minRowHeight, height)))
            .scaleEffect(hovering && !dragging ? 1.05 : 1)
            .contentTransition(.symbolEffect(.replace))
            // 계획 블록의 아이콘은 누르면 바뀐다 — 그 자리를 적어 둔다 (→ 끌기 제스처의 onEnded).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if seg.isPlanBlock { glyphFrames.frames[seg.id] = frame }
            }
        }
        // 알약도 줄 키를 따른다. 30분짜리가 한 시간처럼 보이면 눈금이 거짓말을 한다.
        .frame(width: Self.pillWidth, height: max(Self.minRowHeight, height))
        .shadow(color: seg.isGhost ? .clear : seg.color.opacity(dragging ? 0.45 : (hovering ? 0.35 : 0.22)),
                radius: dragging ? 9 : (hovering ? 6 : 3), y: dragging ? 5 : 2)
    }

    private func helpText(_ seg: TimeSegment) -> String {
        if seg.isGhost { return String(localized: "\(seg.title) — 삭제됨 · 우클릭으로 되살리기") }
        let isRoutine: Bool = { if case .fixedRoutine = seg.source { return true }; return false }()
        switch (hostsNested(seg), isRoutine) {
        case (true, true):
            return String(localized: "\(seg.title) — 눌러서 보기·수정 · 위아래로 끌어 시각 이동(15분 단위) · 오른쪽 절반을 끌면 이 시간 안에 일정 추가 · 우클릭으로 오늘만 삭제")
        case (true, false):
            return String(localized: "\(seg.title) — 눌러서 보기·수정 · 위아래로 끌어 시각 이동(15분 단위) · 오른쪽 절반을 끌면 이 시간 안에 일정 추가 · 우클릭으로 더 보기")
        default:
            if seg.isPlanBlock {
                return String(localized: "\(seg.title) — 눌러서 보기·수정 · 알약 아이콘을 누르면 바뀜 · 위아래로 끌어 시각 이동(15분 단위) · 우클릭으로 더 보기")
            }
            return String(localized: "\(seg.title) — 눌러서 보기·수정 · 위아래로 끌어 시각 이동(15분 단위) · 우클릭으로 더 보기")
        }
    }

    /// 얹힌 것이 서는 자리 — 자의 몇 할부터 오른쪽인가. 단단한 일정은 이 앞까지만 차지한다.
    private static let nestSplit: CGFloat = 0.45
    /// 안에 무엇을 그어 넣을 만큼 긴가. 한 시간이면 46pt — 15분 한 칸을 그을 수 있다.
    private static let minHostHours = 1.0

    /// **그 시간 안에 겹쳐 놓을 수 있는 자리인가.** 이미 단단히 잡혀 있는 긴 일정 —
    /// 고정 루틴과 시각이 박힌 계획 블록.
    ///
    /// 여기 얹히는 것은 자기 시간을 새로 쓰지 않는다. 회사 아홉 시간 안의 회의는 그 아홉 시간을
    /// 이미 센 뒤라, 남은 시간에서 또 빼면 두 번 깎인다 (→ `isNested`는 모든 셈에서 빠진다).
    ///
    /// 끼니는 여기 없다. 끼니는 그 자신이 남의 위에 얹히는 쪽이다.
    private func hostsNested(_ seg: TimeSegment) -> Bool {
        guard !seg.isGhost, !seg.isNested, !seg.isFlexible else { return false }
        guard seg.logicalDuration >= Self.minHostHours else { return false }
        switch seg.source {
        case .fixedRoutine, .planBlock: return true
        case .quotaSession, .none: return false
        }
    }

    /// **이 시간 안.** 단단한 일정의 오른쪽 절반 — 여기를 위아래로 끌면 그 일정 안에
    /// 겹쳐 놓을 시간이 그려진다.
    ///
    /// 왼쪽 절반(알약과 제목)은 여전히 그 일정 자신이라 끌면 통째로 옮겨진다. 둘이 한 띠 안에
    /// 나란히 있어서, 무엇을 잡을지는 **어디를 짚느냐**가 정한다 — 단추를 찾을 필요가 없다.
    ///
    /// 이 판은 모든 알약보다 아래에 깔린다(z). 얹힌 것·겹친 것은 그대로 잡아 옮길 수 있다.
    @ViewBuilder
    private func nestSurface(_ host: TimeSegment, rect: CGRect) -> some View {
        let key = host.source.key
        // 다른 알약을 끌고 지나가는 중이면 점선을 안 세운다 — 여기에 놓으라는 말로 오해한다.
        let hovering = nestHover == key && dragId == nil
        let drawing = nestScrub.flatMap { $0.hostKey == key && $0.isDrawn ? $0 : nil }

        ZStack(alignment: .topLeading) {
            if let s = drawing {
                // 그은 만큼 그 일정의 색으로 밝아진다 — 무엇 **안에** 넣는지가 색으로 읽힌다.
                let top = y(s.start) - rect.minY
                let height = max(8, y(s.end) - y(s.start))
                RoundedRectangle.soft(Corner.card)
                    .fill(host.color.opacity(0.16))
                    .overlay(RoundedRectangle.soft(Corner.card)
                        .strokeBorder(host.color.opacity(0.65), lineWidth: 1.5))
                    .frame(width: rect.width, height: height)
                    .offset(y: top)
                Text("\(formatHour(s.start)) – \(formatHour(s.end)) · \(formatDuration(s.hours))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(host.color)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText())
                    .offset(x: 10, y: top + max(0, height / 2 - 8))
            } else if hovering {
                // 손이 오르면 자리가 점선으로 선다 — 여기가 '이 시간 안'이라는 것.
                RoundedRectangle.soft(Corner.card)
                    .strokeBorder(host.color.opacity(0.3), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                    .frame(width: rect.width, height: rect.height)
                    .transition(.opacity)
            }
        }
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onHover { nestHover = $0 ? key : (nestHover == key ? nil : nestHover) }
        .animation(Motion.hover, value: hovering)
        .hoverCursor(.crosshair)
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.trackSpace))
                .onChanged { v in
                    let at = nestHour(v.location.y, in: host)
                    if nestScrub?.hostKey == key {
                        if nestScrub?.current != at { Haptic.tick() }
                        nestScrub?.current = at
                    } else {
                        selection = nil
                        openGap = nil
                        nestScrub = NestScrub(hostKey: key,
                                              anchor: nestHour(v.startLocation.y, in: host),
                                              current: at)
                    }
                }
                .onEnded { _ in
                    guard let s = nestScrub, s.hostKey == key else { return }
                    nestScrub = nil
                    guard s.isDrawn else { return }
                    Haptic.snap()
                    onAddWithinRoutine(s.start, s.hours)
                }
        )
        .help(String(localized: "\(host.title) 시간 안에 일정 추가 (회의 등)"))
        .offset(x: Self.gutter + rect.minX, y: rect.minY)
    }

    /// 자 위 높이 → 시각. 15분 격자에 붙이고 **그 일정의 머리와 발치 안**에 가둔다.
    private func nestHour(_ y: CGFloat, in host: TimeSegment) -> Double {
        let low = (max(host.logicalStart, window.start) * 4).rounded(.up) / 4
        let high = (min(host.logicalStart + host.logicalDuration, window.end) * 4).rounded(.down) / 4
        return min(max(trackHour(y), low), max(low, high))
    }

    /// 우클릭으로 열었을 때 **몇 시부터 한 시간**을 제안할지.
    ///
    /// 지금이 그 띠 안이면 **다음 15분**부터 — 10:59에 회사 띠에서 열었는데 09:00이 뜨면
    /// 사람이 다이얼을 여덟 번 돌려야 한다. 오늘이 아니거나 이미 지난 띠면 머리에서 시작한다.
    /// 이미 얹어 둔 일정이 있으면 그 뒤로 비켜 세운다.
    private func nestSuggestion(_ seg: TimeSegment) -> (start: Double, hours: Double) {
        let head = seg.logicalStart
        let tail = seg.logicalStart + seg.logicalDuration
        var start = head
        if isToday {
            let now = DayTimelineRow.hourOfDay(Date())
            if now > head, now < tail { start = (now * 4).rounded(.up) / 4 }
        }
        // 같은 띠 안에 이미 얹힌 일정들 뒤로.
        for nested in segments.filter({ $0.isNested && !$0.isGhost })
            .sorted(by: { $0.logicalStart < $1.logicalStart })
        {
            let end = nested.logicalStart + nested.logicalDuration
            if start < end - 1e-6, nested.logicalStart < tail - 1e-6 { start = end }
        }
        start = min(max(start, head), max(head, tail - 0.25))
        return (start, min(1, max(0.25, tail - start)))
    }

    /// 이 조각의 계획이 끝 시각을 지났는데 안 찍혔는가. 루틴 이름의 블록은 묻지 않는다 —
    /// 무지개 칸을 차지한 것만 해야 할 일이다 (→ TodoLoad.colorNames).
    /// 오른쪽 자리에서 사람이 고른 칸 (2열 → 0, 3열 → 1 …).
    private func rightPins(_ segs: [TimeSegment]) -> [String: Int] {
        let pins = ColumnPin.load(columnPinsRaw)
        var result: [String: Int] = [:]
        for seg in segs {
            if let col = pins[ColumnPin.key(seg, on: date)], col >= 2 { result[seg.id] = col - 2 }
        }
        return result
    }

    /// 지금 몇 열에 서 있고, 몇 열까지 고를 수 있는가.
    /// 오른쪽에 둘 이상 나란히 서는 묶음이면 3열까지(그 이상이면 그만큼), 혼자면 2열까지.
    /// 3열에 고정해 둔 것은 혼자여도 3열을 계속 보여 준다 — 되돌릴 길이 있어야 한다.
    private func columnChoice(_ seg: TimeSegment, dug: Set<String>, right: [String: Lane]) -> (current: Int, count: Int) {
        if dug.contains(seg.id) {
            return (1, 2)
        }
        let lane = right[seg.id] ?? Lane(index: 0, count: 1)
        return (lane.index + 2, max(2, lane.count + 1, lane.index + 2))
    }

    private func setColumn(_ seg: TimeSegment, _ column: Int?) {
        Haptic.tick()
        withAnimation(Motion.squish) {
            columnPinsRaw = ColumnPin.set(columnPinsRaw, key: ColumnPin.key(seg, on: date), column: column)
        }
    }

    /// 이 일정을 품고 있는 긴 일정의 이름 (회사).
    private func hostTitle(of seg: TimeSegment) -> String? {
        segments.first { h in
            h.id != seg.id && hostsNested(h) && !h.isGhost
                && h.start <= seg.start + 1e-6 && seg.end <= h.end + 1e-6
        }?.title
    }

    /// 끝 시각이 이미 지났는가 — 지난 날은 전부, 오늘은 끝난 것만.
    private func hasEnded(_ seg: TimeSegment) -> Bool {
        guard !seg.isGhost else { return false }
        let end = seg.scheduledStart(on: date).addingTimeInterval(seg.logicalDuration * 3600)
        return end <= max(minuteTick, Date())
    }

    private func isOverdue(_ seg: TimeSegment) -> Bool {
        _ = stillGoingRaw
        guard let block = planBlock(seg), block.reviewStatus == nil,
              !(StillGoing.contains(block) && Calendar.current.isDateInToday(date)),
              todoLoad?.colorName(for: block) != nil else { return false }
        let end = seg.scheduledStart(on: date).addingTimeInterval(seg.logicalDuration * 3600)
        return end <= max(minuteTick, Date())
    }

    /// "끝냈나요?" — 누르면 달성 · 부분 달성 · 건너뜀을 고른다. 상단 뱃지와 같은 물음 (→ OverdueAskBadge).
    private func overdueAsk(_ block: PlanBlock) -> some View {
        Menu {
            Button {
                StillGoing.mark(block)
            } label: {
                Label("아직 하는 중", systemImage: "play.fill")
            }
            Divider()
            ForEach(ReviewStatus.allCases) { status in
                Button {
                    Haptic.tick()
                    withAnimation(Motion.squish) {
                        block.reviewStatus = status
                        try? context.save()
                    }
                } label: {
                    Label(status.label, systemImage: status.systemImage)
                }
            }
        } label: {
            Label("끝냈나요?", systemImage: "questionmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.14), in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("시간이 지났습니다. 끝냈는지 골라 주세요")
    }

    private static func showsCheck(width: CGFloat) -> Bool { width >= pillWidth + 120 }

    /// 동그라미의 윗변 — 줄 안에서. 키가 넉넉하면 첫 줄 글씨 옆, 낮으면 가운데.
    private static func checkTop(height: CGFloat) -> CGFloat {
        height >= 38 ? 7 : max(0, (height - 22) / 2)
    }

    /// **동그라미끼리 포개지지 않게.** 짧은 일정도 줄 키는 22pt라 15분짜리 바로 뒤에 다음 일정이 붙으면
    /// 두 동그라미가 반쯤 겹쳤다. 같은 오른쪽 끝에 선 동그라미를 위에서부터 보며, 앞 것과 겹치면 아래 것을 내린다.
    /// 끄는 중인 일정은 빼고 센다 — 손을 따라 움직이는 동안 이웃 동그라미가 출렁이지 않게.
    private func checkDrops(_ segs: [TimeSegment], lanes: [String: Lane], laned: [TimeSegment],
                            right: [String: Lane], dug: Set<String>, trackWidth: CGFloat) -> [String: CGFloat] {
        let size: CGFloat = 22, spacing: CGFloat = 3
        let circles: [(id: String, edge: Int, top: CGFloat)] = segs.compactMap { seg in
            guard seg.id != dragId, planBlock(seg) != nil,
                  let f = frame(for: seg, lanes: lanes, laned: laned, right: right, dug: dug, trackWidth: trackWidth),
                  Self.showsCheck(width: f.width) else { return nil }
            let edge = f.maxX + checkReach(seg, frame: f, lanes: lanes, laned: laned, dug: dug, trackWidth: trackWidth)
            return (seg.id, Int(edge.rounded()), f.minY + Self.checkTop(height: f.height))
        }
        var drops: [String: CGFloat] = [:]
        for (_, column) in Dictionary(grouping: circles, by: \.edge) {
            var floor = -CGFloat.infinity
            for c in column.sorted(by: { ($0.top, $0.id) < ($1.top, $1.id) }) {
                let top = max(c.top, floor)
                if top > c.top { drops[c.id] = top - c.top }
                floor = top + size + spacing
            }
        }
        return drops
    }

    /// **동그라미는 늘 자 오른쪽 끝에.** 1시간 넘는 블록은 오른쪽 절반을 '이 시간 안' 자리로 비워 두느라
    /// 왼쪽 45%만 차지한다 (→ `frame(for:)`). 동그라미가 그 끝에 붙으니 짧은 블록·얹힌 일정은 오른쪽 끝,
    /// 긴 블록은 화면 가운데에 서서 한 줄로 읽히지 않았다. 혼자 선 긴 블록만 내보낸다 — 둘로 갈린 칸은
    /// 오른쪽에 다른 일정이 서 있다.
    private func checkReach(_ seg: TimeSegment, frame f: CGRect, lanes: [String: Lane], laned: [TimeSegment],
                            dug: Set<String>, trackWidth: CGFloat) -> CGFloat {
        guard hostsNested(seg), !dug.contains(seg.id), !isOverlay(seg, laned: laned),
              (lanes[seg.id]?.count ?? 1) <= 1 else { return 0 }
        return max(0, trackWidth - f.maxX)
    }

    /// 오른쪽 동그라미 — 누르면 끝낸 것이 되고, 다시 누르면 풀린다 (→ SoftCheck, ReflectionRow의 같은 손짓).
    /// 옆 회고 판과 같은 표시라 어느 쪽에서 눌러도 양쪽이 함께 바뀐다.
    private func checkButton(_ block: PlanBlock, color: Color) -> some View {
        SoftCheck(status: block.reviewStatus, color: color) {
            block.reviewStatus = block.reviewStatus == nil ? .done : nil
            try? context.save()
        }
        .help(block.reviewStatus == nil ? "끝냈다고 표시한다" : "표시를 지운다 (적어 둔 회고는 그대로 남습니다)")
    }

    /// 루틴·끼니 한 칸을 눌러 상세를 열 때 함께 쥐여 줄 '이 칸 지우기'.
    /// 우클릭 메뉴의 삭제와 **같은 글자, 같은 일**이다 (→ SegmentActions.delete).
    private func dayAction(_ seg: TimeSegment) -> RoutineDayAction? {
        guard !seg.isGhost else { return nil }
        let a = actions
        return RoutineDayAction(label: seg.deleteLabel(on: day, isToday: isToday)) { a.delete(seg) }
    }

    private func edit(_ seg: TimeSegment) {
        guard !seg.isGhost else { return }
        switch seg.source {
        case .planBlock(let blk):
            onEditBlock(blk)
        case .fixedRoutine(let name):
            if let r = routines.first(where: { $0.name == name }) { onEditRoutine(r, dayAction(seg)) }
        case .quotaSession(let name, _):
            if let r = quotaRoutines.first(where: { $0.name == name }) { onEditRoutine(r, dayAction(seg)) }
        case .none:
            break
        }
    }

    /// 손이 떨린 정도인가, 정말 끈 것인가. 2pt를 넘어야 끌기로 본다.
    private func moved(_ translation: CGSize) -> Bool {
        abs(translation.width) > 2 || abs(translation.height) > 2
    }

    /// "09:00–18:00 · 9h". 자정을 넘기는 잠은 끝 시각을 다음 날 시각으로 적는다.
    ///
    /// - Parameter start: 이 시각에 선 것처럼 적는다. 끄는 동안에는 **놓일 시각**을 넣는다 —
    ///   알약은 손을 따라 내려가는데 옆의 글씨는 원래 시각을 그대로 말하고 있어서,
    ///   몇 시에 놓이는지는 놓아 본 뒤에야 알 수 있었다.
    /// - Parameter room: 글씨가 설 폭(pt). 모자라면 길이를, 그래도 모자라면 끝 시각을 뗀다.
    private func timeRange(_ seg: TimeSegment, start: Double? = nil, room: CGFloat = .infinity) -> String {
        let from = start ?? seg.logicalStart
        let end = (from + seg.logicalDuration).truncatingRemainder(dividingBy: 24)
        if room < 72 { return formatHour(from) }
        if room < 100 { return "\(formatHour(from))–\(formatHour(end))" }
        // 시각은 그대로, 길이만 규칙을 따른다 — 09–18시 회사가 점심을 빼면 8h다.
        let inner = overlapRule == .subtractInner ? TimelineLayout.innerOverlap(of: seg, among: segments) : 0
        return "\(formatHour(from))–\(formatHour(end)) · \(shortHours(max(0, seg.logicalDuration - inner)))"
    }

    // MARK: 자리 셈

    private func y(_ hour: Double) -> CGFloat {
        CGFloat(hour - window.start) * Self.hourHeight
    }

    /// 세로 위치 → 시각. 15분 격자에 붙인다.
    private func hour(atY y: CGFloat) -> Double {
        let raw = window.start + Double(y / Self.hourHeight)
        return min(max((raw * 4).rounded() / 4, window.start), window.end)
    }

    private func frame(for seg: TimeSegment, lanes: [String: Lane], laned: [TimeSegment],
                       right: [String: Lane] = [:], dug: Set<String> = [],
                       trackWidth w: CGFloat) -> CGRect? {
        guard let vis = window.clamp(seg.start, seg.end) else { return nil }
        let top = y(vis.start)
        // 짧은 일도 알약 하나와 글씨 한 줄은 들어간다. 겹칠 몫은 칸 나누기가 미리 셌다.
        let height = max(Self.minRowHeight, y(vis.end) - y(vis.start) - 3)

        // 회사 막대에 파고든 것 — 등뼈 위, 회사 알약과 같은 x에 선다 (→ `dugIn`).
        if dug.contains(seg.id) { return CGRect(x: 0, y: top, width: w, height: height) }

        // 루틴 안 일정, 다른 일정 위에 겹친 끼니는 칸을 따로 갖지 않고 오른쪽에 얹는다.
        /// 오른쪽 자리 — 거기 서는 것끼리 겹치면 나눠 선다 (→ `right`).
        func rightSide() -> CGRect {
            let x = w * Self.nestSplit
            let room = max(Self.pillWidth, w - x)
            guard let lane = right[seg.id], lane.count > 1 else {
                return CGRect(x: x, y: top, width: room, height: height)
            }
            let gap: CGFloat = 6
            let col = max(Self.pillWidth, (room - gap * CGFloat(lane.count - 1)) / CGFloat(lane.count))
            return CGRect(x: x + CGFloat(lane.index) * (col + gap), y: top, width: col, height: height)
        }
        if isOverlay(seg, laned: laned) { return rightSide() }
        guard let lane = lanes[seg.id], lane.count > 1 else {
            // **단단히 잡힌 긴 일정은 왼쪽 절반만 차지한다.**
            //
            // 09–18시 회사가 자를 통째로 덮고 있으면 그 아홉 시간 어디를 짚어도 잡히는 것은
            // 회사뿐이라, 그 **안에** 무엇을 넣으려고 끌면 회사가 통째로 움직인다.
            // 오른쪽 절반을 비워 두면 그 자리가 곧 '이 시간 안'이 된다 — 얹힌 것이 이미
            // 서는 자리와 같은 x다 (→ `overlaysOther`). 왼쪽은 그대로 회사를 잡아 옮긴다.
            let width = hostsNested(seg) ? w * Self.nestSplit : w
            return CGRect(x: 0, y: top, width: width, height: height)
        }
        // 둘이 겹치면 **얹힌 것과 같은 선**(45%)에서 가른다.
        //
        // ⚠️ 한때 반반 + 틈 8pt로 갈랐다. 회사 위에 얹힌 회의는 45%에 서는데, 회사와 겹친
        //    보통 블록은 50%+8에 서서 오른쪽 칸의 알약들이 한 줄에 안 섰다 — 같은 '회사 옆'인데
        //    어떻게 거기 왔느냐에 따라 x가 달랐다. 오른쪽 칸은 어디서 왔든 한 선에서 시작한다.
        //
        // ⚠️ 셋 이상이면 한때 자를 똑같이 셋으로 갈랐다. 그러면 09:30에 셋이 겹친 것 하나 때문에 회사 09–18에 이어진
        //    묶음 전체가 세 칸이 되어, 오후의 혼자 선 블록들은 33%에, 회사 위에 얹힌 13시 식사는 45%에 섰다.
        //    첫 칸만 왼쪽에 두고 나머지는 오른쪽 자리에서 **그 시각에 겹친 것끼리만** 나눈다 (→ `right`).
        let split = w * Self.nestSplit
        return lane.index == 0
            ? CGRect(x: 0, y: top, width: split, height: height)
            : rightSide()
    }

    struct Lane {
        let index: Int
        let count: Int
    }

    /// **회사 막대에 파고들어 서는 것들.** 회사 09–18 한가운데 13시 식사는 늘 오른쪽 칸을 따로 세워
    /// 하루가 두 줄로 읽혔다. 그 시간엔 회사를 비우고 식사를 하는 것이니, 회사 막대 위에 겹쳐 세우고
    /// 그 둘레만 끊는다 — 하루는 한 줄로 남는다.
    ///
    /// - 막대 위에 서는 것끼리는 겹치지 않는다. 서로 겹친 묶음(09:00 [6기]와 09:30 [LC])에서는 **먼저 시작한
    ///   하나**만 들어가고, 나머지는 오른쪽에 — 이제 혼자이니 폭을 다 쓴다. 셋이 나란히 서던 것이 둘로 준다.
    /// - 회사 시작에 붙은 것도 들어간다. 그러면 회사의 머리 글씨(시각·제목)를 그 아래로 내린다 (`labelDrop`).
    ///   글씨가 설 40pt 안에서 시작하는 다른 것은 들어가지 않는다 — 글씨와 부딪친다.
    /// - Returns: `inside` — 회사 같은 일정 안에 들어 있어 열을 고를 수 있는 것 (우클릭 '1열로/2열로').
    private func dugIn(_ candidates: [TimeSegment], laned: [TimeSegment],
                       lanes: [String: Lane])
    -> (dug: Set<String>, labelDrop: [String: CGFloat], inside: Set<String>) {
        let labelRoom: CGFloat = 40
        let pins = ColumnPin.load(columnPinsRaw)
        let mode = columnMode
        let hosts = laned.filter { h in
            hostsNested(h) && (lanes[h.id].map { $0.index == 0 } ?? true)
        }
        var dug = Set<String>()
        var drops: [String: CGFloat] = [:]
        var insideAll = Set<String>()
        for h in hosts {
            let inside = candidates
                .filter { $0.id != h.id && !$0.isGhost && !dug.contains($0.id)
                    && h.start <= $0.start + 1e-6 && $0.end <= h.end + 1e-6 }
            insideAll.formUnion(inside.map(\.id))
            // 사람이 1열로 고른 것이 먼저, 그다음 시작 순. 2열로 고른 것은 들이지 않는다.
            let pinned = { (seg: TimeSegment) in pins[ColumnPin.key(seg, on: date)] }
            // 넓게: 사람이 1열로 고른 것만 들인다. 나머지는 모두 제 칸을 갖는다.
            let order = inside
                .filter { (pinned($0) ?? 0) < 2 }
                .filter { mode != .wide || pinned($0) == 1 }
                .sorted { a, b in
                    let pa = pinned(a) == 1, pb = pinned(b) == 1
                    if pa != pb { return pa }
                    return a.start != b.start ? a.start < b.start : a.end > b.end
                }
            // 서로 겹치지 않게 하나씩.
            var picked: [TimeSegment] = []
            for seg in order where !picked.contains(where: { $0.start < seg.end - 1e-6 && seg.start < $0.end - 1e-6 }) {
                picked.append(seg)
            }
            picked.sort { $0.start < $1.start }
            // 회사 글씨 자리 — 시작에 붙은 것들을 건너 그 아래로.
            var labelY = y(h.start)
            for seg in picked where y(seg.start) < labelY + labelRoom {
                labelY = max(labelY, y(seg.end))
            }
            // 글씨가 막대 끝을 넘어가면 내리지 않는다 — 시작에 붙은 것들은 오른쪽에 둔다.
            // 사람이 1열로 고른 것은 그대로 둔다 — 고른 자리를 앱이 무르면 안 된다.
            // 좁게: 글씨는 막대 위에서 40pt가 비는 첫 자리로 옮긴다. 그런 자리가 없으면 자동과 같이 오른쪽에 둔다.
            //
            // ⚠️ 한때 좁게에서는 아무것도 빼지 않고 자리가 없으면 글씨를 맨 위에 겹쳐 두었다. 21:00–22:30 운동 안에
            //    21:00–22:00 코칭이 들어가자 두 줄의 시각·제목이 한 자리에 포개져 어느 것도 읽히지 않았다.
            //    '좁게'는 겹치지 않는 한 좁게다 — 글씨가 겹치는 것도 겹치는 것이다.
            let isPinned = { (seg: TimeSegment) in pinned(seg) == 1 }
            if mode == .compact {
                labelY = y(h.start)
                for seg in picked {
                    if y(seg.start) - labelY >= labelRoom { break }
                    labelY = max(labelY, y(seg.end))
                }
                if labelY + labelRoom > y(h.end) { labelY = y(h.start) }
            }
            if labelY + labelRoom > y(h.end) {
                labelY = y(h.start)
                picked.removeAll { y($0.start) < labelY + labelRoom && !isPinned($0) }
            }
            // 글씨 자리와 부딪치는 것은 빼낸다 (내린 글씨 바로 아래에서 시작하는 것).
            picked.removeAll { y($0.start) >= labelY && y($0.start) < labelY + labelRoom && !isPinned($0) }
            // 사람이 1열로 고른 것이 글씨 자리에 남았으면 글씨를 그 아래로 내린다 —
            // 막대 끝을 조금 넘더라도 두 글씨가 한 자리에 포개지는 것보다 낫다.
            for seg in picked where y(seg.start) < labelY + labelRoom && y(seg.end) > labelY + 0.5 {
                labelY = max(labelY, y(seg.end))
            }
            if labelY > y(h.start) + 0.5 { drops[h.id] = labelY - y(h.start) }
            dug.formUnion(picked.map(\.id))
        }
        return (dug, drops, insideAll)
    }

    /// 칸을 따로 갖지 않고 오른쪽에 얹히는가 — 루틴 안 일정, 다른 일정 위에 겹친 끼니.
    private func isOverlay(_ seg: TimeSegment, laned: [TimeSegment]) -> Bool {
        seg.isNested
            || (seg.isFlexible && laned.contains { $0.start < seg.end - 1e-6 && seg.start < $0.end - 1e-6 })
    }

    // MARK: 겹친 일정 펼쳐 보기

    /// 서로 이어 겹치는 묶음 중 **둘 이상**인 것. 회사처럼 안에 일정을 품는 긴 루틴은 바탕이라 세지 않는다 —
    /// 회사 안의 회의 하나까지 '겹침'이라 부르면 날마다 뱃지가 선다.
    private func overlapClusters(_ segs: [TimeSegment]) -> [[TimeSegment]] {
        let items = segs.filter { !hostsNested($0) }.sorted { $0.start < $1.start }
        var result: [[TimeSegment]] = []
        var cluster: [TimeSegment] = []
        var end = -Double.infinity
        for seg in items {
            if !cluster.isEmpty, seg.start >= end - 1e-6 {
                if cluster.count >= 2 { result.append(cluster) }
                cluster = []
                end = -Double.infinity
            }
            cluster.append(seg)
            end = max(end, seg.end)
        }
        if cluster.count >= 2 { result.append(cluster) }
        return result
    }

    private func overlapBadge(_ cluster: [TimeSegment], trackWidth: CGFloat) -> some View {
        let id = cluster.first!.id
        let top = cluster.map(\.start).min() ?? 0
        return Button {
            openOverlap = openOverlap == id ? nil : id
        } label: {
            Label("겹침 \(cluster.count)", systemImage: "square.stack")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .floatingBackdrop(in: Capsule())
                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("같은 시간에 겹친 일정 \(cluster.count)개를 펼쳐 봅니다")
        .popover(isPresented: Binding(get: { openOverlap == id },
                                      set: { if !$0, openOverlap == id { openOverlap = nil } }),
                 arrowEdge: .leading) {
            overlapList(cluster)
        }
        .frame(width: trackWidth, alignment: .trailing)
        .offset(x: Self.gutter, y: max(0, y(max(top, window.start)) - 12))
    }

    // MARK: 세 줄 → 두 줄

    /// 한 시각에 **셋 이상** 나란히 서는 구간과 거기 선 것들.
    struct Crowd {
        let start: Double
        let end: Double
        let items: [TimeSegment]
        /// 가장 붐빌 때 나란히 서는 수 = 줄 수.
        let columns: Int
        /// 같은 날 같은 겹침을 알아보는 열쇠 — 제목과 시각으로 (블록 열쇠는 재실행마다 바뀐다).
        let key: String
    }

    /// 칸을 나누는 것 모두(회사 같은 바탕 포함)를 세어, 동시에 셋 이상인 구간을 이어 붙여 돌려준다.
    /// - Parameter dug: 회사 막대에 파고든 것 (→ `dugIn`). 칸을 따로 차지하지 않으니 줄 수에 안 센다.
    private func crowdedSpans(_ segs: [TimeSegment], dug: Set<String> = []) -> [Crowd] {
        let marks = Array(Set(segs.flatMap { [$0.start, $0.end] })).sorted()
        guard marks.count > 1 else { return [] }
        var spans: [(start: Double, end: Double, items: [TimeSegment], columns: Int)] = []
        for i in 0..<(marks.count - 1) {
            let mid = (marks[i] + marks[i + 1]) / 2
            let active = segs.filter { $0.start < mid && mid < $0.end && !dug.contains($0.id) }
            guard active.count >= 3 else { continue }
            if var last = spans.last, abs(last.end - marks[i]) < 1e-6 {
                let more = active.filter { a in !last.items.contains { $0.id == a.id } }
                last.end = marks[i + 1]
                last.items += more
                last.columns = max(last.columns, active.count)
                spans[spans.count - 1] = last
            } else {
                spans.append((marks[i], marks[i + 1], active, active.count))
            }
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: date)
        return spans.map { span in
            let sig = span.items.map { "\($0.title)@\($0.logicalStart)" }.sorted().joined(separator: ",")
            return Crowd(start: span.start, end: span.end, items: span.items.sorted { $0.logicalStart < $1.logicalStart },
                         columns: span.columns, key: "\(day)|\(sig)")
        }
    }

    private func crowdBadge(_ crowd: Crowd, trackWidth: CGFloat) -> some View {
        Button {
            openCrowd = openCrowd == crowd.key ? nil : crowd.key
        } label: {
            Label("\(crowd.columns)줄 · 2줄로 줄이기", systemImage: "rectangle.split.3x1")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .floatingBackdrop(in: Capsule())
                .overlay(Capsule().strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("한 시간에 셋 이상 나란히 서 있습니다 — 옮기거나 빼면 두 줄로 돌아옵니다")
        .popover(isPresented: Binding(get: { openCrowd == crowd.key },
                                      set: { if !$0, openCrowd == crowd.key { openCrowd = nil } }),
                 arrowEdge: .leading) {
            crowdPanel(crowd)
        }
        .frame(width: trackWidth, alignment: .trailing)
        .offset(x: Self.gutter, y: max(0, y(max(crowd.start, window.start)) - 12))
    }

    /// 세 줄 안내 판. 겹친 것마다 **두 줄로 돌아가는 길**을 단추로 준다.
    /// 회사처럼 안에 일정을 품는 루틴은 바탕이라 옮기라고 하지 않는다.
    private func crowdPanel(_ crowd: Crowd) -> some View {
        // 겹친 구간이 끝나는 때(15분 올림) — 여기로 미루면 그 자리에서 빠진다.
        let after = min(23.75, (crowd.end * 4).rounded(.up) / 4)
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(crowd.columns)줄로 겹쳤어요")
                    .font(.title3.weight(.semibold))
                Text("한 시간에 셋 이상 나란히 서면 글자가 좁아져 읽기 어렵습니다. 옮기거나 빼서 두 줄로 줄여 보세요.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(crowd.items) { seg in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(seg.color).frame(width: 9, height: 9)
                        Text(timeRange(seg))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(seg.title)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .font(.body)

                    if hostsNested(seg) {
                        Text("바탕 루틴 — 그대로 둡니다")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 17)
                    } else {
                        HStack(spacing: 6) {
                            if seg.logicalStart < after - 1e-6 {
                                Button("\(formatHour(after))로 미루기") {
                                    openCrowd = nil
                                    actions.move(seg, deltaHours: after - seg.logicalStart)
                                }
                            }
                            if let block = planBlock(seg) {
                                Button("시각 무르기") {
                                    openCrowd = nil
                                    onClearTime(block)
                                }
                                .help("시각을 지우고 시간대 자리로 돌려놓습니다 (그날 계획에는 남습니다)")
                                Button("할 일로 되돌리기") {
                                    openCrowd = nil
                                    onReturnToBacklog(block)
                                }
                            } else {
                                Button("오늘은 빼기") {
                                    openCrowd = nil
                                    actions.delete(seg)
                                }
                                .help("이 날만 뺍니다. 루틴은 그대로입니다")
                            }
                        }
                        .buttonStyle(.bordered)
                        .padding(.leading, 17)
                    }
                }
            }

            Divider()
            HStack {
                Text("꼭 함께여야 하면")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("이대로 두기") {
                    openCrowd = nil
                    var kept = keptCrowds
                    kept.insert(crowd.key)
                    // 오래된 것은 흘려보낸다 — 날짜가 열쇠에 들어 있어 지난 날 것은 다시 쓸 일이 없다.
                    keptCrowdsRaw = Array(kept).sorted().suffix(200).joined(separator: "\n")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(width: 400)
    }

    /// 겹친 일정을 시각 순으로 한 줄씩. 누르면 그 일정을 연다 (알약을 누른 것과 같다).
    private func overlapList(_ cluster: [TimeSegment]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("같은 시간에 겹친 일정")
                .font(.body.weight(.semibold))
                .padding(.bottom, 4)
            ForEach(cluster.sorted { $0.logicalStart < $1.logicalStart }) { seg in
                Button {
                    openOverlap = nil
                    edit(seg)
                } label: {
                    HStack(spacing: 8) {
                        Circle().fill(seg.color).frame(width: 9, height: 9)
                        Text(timeRange(seg))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(seg.title)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.body)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingCursor()
            }
        }
        .padding(14)
        .frame(minWidth: 280)
    }

    /// 겹치는 일정은 옆으로 나란히 세운다. id → (몇 번째 칸, 모두 몇 칸).
    ///
    /// 서로 이어 겹치는 **묶음마다** 칸 수를 따로 센다 — 오전에 둘이 겹쳤다고 오후 일정까지
    /// 반쪽이 되지 않게.
    /// - Parameter minHours: 짧은 일도 화면에서는 이만큼 차지한다. 시각으로는 안 겹쳐도
    ///   알약이 겹쳐 보이면 나란히 세운다.
    /// 오른쪽 자리를 나눈다 — `lanes`와 같되 **사람이 고른 칸**(pins: id → 칸 번호)을 먼저 앉힌다.
    /// 고른 칸이 그 시각에 이미 차 있으면 앱이 빈 칸을 찾아 준다.
    static func pinnedLanes(_ segs: [TimeSegment], pins: [String: Int]) -> [String: Lane] {
        guard !pins.isEmpty else { return lanes(segs) }
        var result: [String: Lane] = [:]
        // 서로 이어 겹치는 묶음마다 따로 센다.
        var clusters: [[TimeSegment]] = []
        var end = -Double.infinity
        for seg in segs.sorted(by: { $0.start != $1.start ? $0.start < $1.start : $0.end > $1.end }) {
            if clusters.isEmpty || seg.start >= end - 1e-6 { clusters.append([]); end = -Double.infinity }
            clusters[clusters.count - 1].append(seg)
            end = max(end, seg.end)
        }
        for cluster in clusters {
            var cols: [[(Double, Double)]] = []
            var assigned: [String: Int] = [:]
            func free(_ c: Int, _ seg: TimeSegment) -> Bool {
                c >= cols.count || !cols[c].contains { $0.0 < seg.end - 1e-6 && seg.start < $0.1 - 1e-6 }
            }
            func put(_ seg: TimeSegment, _ c: Int) {
                while cols.count <= c { cols.append([]) }
                cols[c].append((seg.start, seg.end))
                assigned[seg.id] = c
            }
            for seg in cluster {
                if let want = pins[seg.id], free(want, seg) { put(seg, want) }
            }
            for seg in cluster where assigned[seg.id] == nil {
                put(seg, (0...cols.count).first { free($0, seg) } ?? cols.count)
            }
            for seg in cluster { result[seg.id] = Lane(index: assigned[seg.id] ?? 0, count: cols.count) }
        }
        return result
    }

    static func lanes(_ segs: [TimeSegment], minHours: Double = 0) -> [String: Lane] {
        var result: [String: Lane] = [:]
        var cluster: [(id: String, lane: Int)] = []
        var laneEnds: [Double] = []
        var clusterEnd = -Double.infinity

        func flush() {
            for item in cluster { result[item.id] = Lane(index: item.lane, count: laneEnds.count) }
            cluster = []
            laneEnds = []
        }

        for seg in segs.sorted(by: { $0.start != $1.start ? $0.start < $1.start : $0.end > $1.end }) {
            if seg.start >= clusterEnd - 1e-6 {
                flush()
                clusterEnd = -Double.infinity
            }
            let lane: Int
            let end = max(seg.end, seg.start + minHours)
            if let open = laneEnds.firstIndex(where: { $0 <= seg.start + 1e-6 }) {
                laneEnds[open] = end
                lane = open
            } else {
                laneEnds.append(end)
                lane = laneEnds.count - 1
            }
            cluster.append((seg.id, lane))
            clusterEnd = max(clusterEnd, end)
        }
        flush()
        return result
    }
}


// MARK: - 빈 시간 채우기

/// 빈 시간에 넣을 수 있는 할 일 한 줄.
struct GapCandidate: Identifiable {
    let token: String
    let title: String
    let hours: Double
    var id: String { token }
}

/// **빈 시간을 누르면 뜨는 채우기 판.**
///
/// 예전에는 "그 길이에 들어가는 할 일 여섯 개" 목록뿐이었다. 고르면 무조건 빈자리 맨 앞에
/// 꽂히고 판이 닫혔다. 다섯 시간을 세 가지로 채우려면 열고 닫기를 세 번 했고, "세 시부터",
/// "오늘은 한 시간만"을 말할 자리가 아예 없었다. 그래서 판이 세 가지를 더 맡는다.
///
/// - **시작 시각**: 빈자리 안에서 15분씩 앞뒤로. 남은 시간이 그때그때 다시 세어진다.
/// - **길이**: 할 일 제 길이를 그대로 쓰거나, 30분·1시간·…·남은 전부 중에서 고른다.
/// - **찾기**: 목록을 여섯 개로 자르지 않는다. 말로 좁힌다.
///
/// 고르고 나면 판은 **넣은 것 바로 뒤의 빈 시간에서 다시 열린다**
/// (→ DayScheduleView.reopenGapAt). 남은 시간이 줄어드는 걸 보며 이어서 채운다.
struct GapFillPopover: View {
    let startHour: Double
    let hours: Double
    let candidates: [GapCandidate]
    /// 찾는 말. 판이 다시 열려도 남아 있어야 같은 말로 이어 고를 수 있다 — 바깥이 들고 있다.
    @Binding var search: String
    /// 지금 몇 시인가. 오늘이 아니면 nil — 이 빈자리 안에 들면 '지금' 단추가 선다.
    var nowHour: Double? = nil
    /// 시작·길이를 **이 판에서** 정할 수 있는가.
    ///
    /// 훑어 잡아 둔 시간에서 열린 판은 false다. 그 자리는 화면의 손잡이로 정하는데,
    /// 판에도 같은 눈금을 두면 어느 쪽이 참인지 둘이 다툰다.
    var adjustable: Bool = true
    /// (드래그 토큰, 시작 시각, 정한 길이 — nil이면 할 일 제 길이)
    let onPick: (String, Double, Double?) -> Void
    /// (시작 시각, 길이, 찾느라 쳐 둔 말 — 새 블록의 제목으로 이어진다)
    let onAddBlock: (Double, Double, String) -> Void
    /// 잡아 둔 시간을 놓는다. 손잡이로 잡은 판에만 있다.
    var onCancel: (() -> Void)? = nil

    /// 15분 격자에 맞춘 빈자리의 앞머리·끝.
    private var gapStart: Double { (startHour * 4).rounded(.up) / 4 }
    private var gapEnd: Double { startHour + hours }
    /// 시작 시각을 여기보다 뒤로는 못 민다 — 15분은 남아야 무엇이든 들어간다.
    private var lastStart: Double { max(gapStart, ((gapEnd - 0.25) * 4).rounded(.down) / 4) }

    /// 사람이 민 시작 시각. nil이면 빈자리 앞머리 그대로다.
    ///
    /// `@State private var start = 0`으로 두고 `onAppear`에서 제자리를 찾게 했더니 판이 뜨는
    /// 첫 그림에서 시각과 '남은 시간'이 한 번 튀었다. 기본값은 들고 있지 않고 그때그때 센다.
    @State private var startOverride: Double?
    /// 사람이 정한 길이. nil이면 "할 일 그대로".
    @State private var length: Double?

    private var start: Double { min(max(startOverride ?? gapStart, gapStart), lastStart) }

    /// 15분 격자에 올린 '지금'. 이 빈자리 안에 들 때만 값이 있다.
    ///
    /// 앞머리와 같은 칸이면 내놓지 않는다 — 이미 거기 서 있는데 단추를 두면 눌러도 아무 일이 없다.
    private var snappedNow: Double? {
        guard let n = nowHour else { return nil }
        let at = (n * 4).rounded(.up) / 4
        guard at > gapStart + 1e-6, at <= lastStart + 1e-6 else { return nil }
        return at
    }

    /// 고른 시작 시각부터 빈자리 끝까지 — 여기 들어가는 만큼만 넣을 수 있다.
    private var available: Double { max(0, (gapEnd - start) * 4).rounded(.down) / 4 }

    /// 길이 단추들. 빈자리에 들어가는 것만 세우고, 마지막은 늘 '남은 전부'.
    private var lengthChoices: [Double] {
        var v = [0.5, 1, 1.5, 2, 3].filter { $0 <= available - 0.25 + 1e-6 }
        if available >= 0.25 { v.append(available) }
        return v
    }

    /// 찾느라 쳐 둔 말. 새 블록을 세우면 그 제목으로 넘어간다.
    private var typedTitle: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shown: [GapCandidate] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return candidates
            .filter { q.isEmpty || $0.title.lowercased().contains(q) }
            // 들어가는 것이 먼저, 그 안에서는 빈자리를 알차게 메우는 긴 것부터.
            .sorted {
                let lhsFits = $0.hours <= available + 1e-6
                let rhsFits = $1.hours <= available + 1e-6
                if lhsFits != rhsFits { return lhsFits }
                if $0.hours != $1.hours { return $0.hours > $1.hours }
                return $0.title < $1.title
            }
    }

    /// 실제로 넣을 길이. nil이면 할 일 제 길이를 그대로 쓴다.
    ///
    /// 길이를 안 정했어도 **통째로는 안 들어가는 할 일**은 남은 만큼만 떼어 넣는다 —
    /// 다섯 시간짜리를 두 시간 빈자리에서 아예 못 고르게 두는 것보다, 두 시간을 떼는 게 낫다.
    private func pickLength(_ item: GapCandidate) -> Double? {
        // 훑어 잡은 시간은 **그 길이가 곧 뜻**이다 — 30분짜리를 두 시간 자리에 잡았으면
        // 두 시간을 쓰겠다는 말이다. 할 일 제 길이로 되돌리지 않는다.
        if !adjustable { return available }
        if let length { return min(length, available) }
        return item.hours > available + 1e-6 ? available : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading

            if adjustable, available >= 0.25 {
                startRow
                lengthRow
            }

            Divider()

            // 몇 개 안 되면 찾을 것도 없다. 다만 찾던 말이 남아 있으면 칸도 남겨야 한다 —
            // 하나씩 넣다 보면 후보가 줄어드는데, 그때 칸만 사라지면 목록이 말없이 걸러진 채 남는다.
            if candidates.count > 6 || !search.isEmpty {
                TextField("할 일 찾기", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                    // 찾는 게 없으면 리턴이 곧 '이 이름으로 새 블록'이다.
                    .onSubmit {
                        guard shown.isEmpty, !typedTitle.isEmpty, available >= 0.25 else { return }
                        onAddBlock(start, available, typedTitle)
                    }
            }

            list

            Divider()

            HStack(spacing: 10) {
                Button {
                    onAddBlock(start, available, typedTitle)
                } label: {
                    Label("이 시간에 새 블록…", systemImage: "plus.circle.fill")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.borderless)
                .disabled(available < 0.25)

                if let onCancel {
                    Spacer(minLength: 4)
                    Button("취소", action: onCancel)
                        .buttonStyle(.borderless)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        // 판이 다른 빈 시간에서 다시 열렸다 — 앞서 민 시각과 정한 길이는 그 빈자리의 것이었다.
        .onChange(of: startHour) { _, _ in startOverride = nil; length = nil }
    }

    // MARK: 머리

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            // 빈자리를 누른 판과 훑어 잡은 판은 말이 다르다. 앞엣것은 '비어 있는 만큼'이고
            // 뒤엣것은 '내가 떼어 낸 만큼'이라, 같은 이름으로 부르면 어느 쪽인지 흐려진다.
            Text(adjustable
                 ? String(localized: "빈 시간 \(formatDuration(hours))")
                 : String(localized: "잡은 시간 \(formatDuration(hours))"))
                .font(.headline)
                .contentTransition(.numericText())
            Text("\(formatHour(gapStart)) – \(formatHour(gapEnd))")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            if !adjustable {
                Text("양끝을 끌어 시각을 맞춥니다")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func canStepStart(_ sign: Double) -> Bool {
        sign < 0 ? start > gapStart + 1e-6 : start < lastStart - 1e-6
    }

    /// 15분 앞(−1)·뒤(+1)로. 빈 시간 밖으로는 안 나간다.
    private func stepStart(_ sign: Double) {
        let at = sign < 0
            ? max(gapStart, ((start - 0.25) * 4).rounded() / 4)
            : min(lastStart, ((start + 0.25) * 4).rounded() / 4)
        startOverride = at
        clampLength(after: at)
    }

    /// 시작 시각 — 15분씩 앞뒤로. 오른쪽에 그 시각부터 남는 시간을 같이 적는다.
    private var startRow: some View {
        HStack(spacing: 6) {
            Text("시작")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .leading)

            HStack(spacing: 6) {
                stepButton("chevron.left", enabled: canStepStart(-1)) { stepStart(-1) }
                Text(formatHour(start))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .frame(minWidth: 52)
                stepButton("chevron.right", enabled: canStepStart(1)) { stepStart(1) }
            }
            // 화살표 둘은 이름이 없다 — VoiceOver 에는 '시작' 한 칸으로, 위·아래로 15분씩.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("시작")
            .accessibilityValue(formatHour(start))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: if canStepStart(1) { stepStart(1) }
                case .decrement: if canStepStart(-1) { stepStart(-1) }
                @unknown default: break
                }
            }

            if let n = snappedNow {
                Button {
                    Haptic.tick()
                    startOverride = n
                    clampLength(after: n)
                } label: {
                    Text("지금")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.squish)
                .disabled(abs(start - n) < 1e-6)
                .opacity(abs(start - n) < 1e-6 ? 0.4 : 1)
            }

            Spacer(minLength: 4)

            Text("남은 \(formatDuration(available))")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
        .animation(Motion.number, value: start)
    }

    /// 길이 — '할 일 그대로'가 기본이고, 필요할 때만 사람이 정한다.
    private var lengthRow: some View {
        HStack(spacing: 6) {
            Text("길이")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    lengthChip(nil, label: String(localized: "할 일 그대로"))
                    ForEach(lengthChoices, id: \.self) { v in
                        lengthChip(v, label: v == available && v > 0.5
                                   ? String(localized: "남은 전부")
                                   : formatDuration(v))
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func lengthChip(_ value: Double?, label: String) -> some View {
        let on = length == value
        return Button {
            Haptic.tick()
            withAnimation(Motion.squish) { length = value }
        } label: {
            Text(label)
                .font(.caption.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.white : Color.primary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(on ? Color.accentColor : Color.primary.opacity(0.06), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.squish)
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tick()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Color.primary.opacity(0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.squish)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    // MARK: 목록

    @ViewBuilder
    private var list: some View {
        if shown.isEmpty {
            Text(search.isEmpty
                 ? String(localized: "아직 요일을 안 정한 할 일이 없습니다.")
                 : String(localized: "찾는 할 일이 없습니다."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        } else {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(shown) { item in
                        row(item)
                    }
                }
            }
            // 여섯 줄쯤에서 자른다 — 판이 화면을 넘지 않으면서 훑기에는 넉넉하다.
            .frame(maxHeight: 196)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func row(_ item: GapCandidate) -> some View {
        let placed = pickLength(item) ?? item.hours
        // 제 길이대로 다 못 들어간 것 — 몇 시간'만' 떼어 넣는다고 말해 준다.
        let clipped = placed < item.hours - 1e-6

        return Button {
            onPick(item.token, start, pickLength(item))
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
                    .frame(width: 14, height: 14)
                Text(item.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(clipped
                     ? String(localized: "\(formatDuration(placed))만")
                     : formatDuration(placed))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(clipped ? Color.accentColor : .secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.04), in: .soft(Corner.chip))
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .disabled(available < 0.25)
    }

    /// 시작 시각을 뒤로 밀어 정해 둔 길이가 안 들어가게 되면, 남은 만큼으로 줄인다.
    /// (`available`은 방금 적은 `startOverride`를 되읽으므로, 새 시각을 그대로 받아서 센다.)
    private func clampLength(after newStart: Double) {
        guard let l = length else { return }
        let room = max(0, (gapEnd - newStart) * 4).rounded(.down) / 4
        guard l > room + 1e-6 else { return }
        length = room >= 0.25 ? room : nil
    }
}

/// 하루 시간표의 받는 자리. 끄는 동안 손의 높이를 계속 알려 준다 — `dropDestination`은
/// 놓는 순간에만 위치를 주어서, 끄는 중에 그 아래 빈 시간을 밝힐 수가 없었다.
struct DayDropDelegate: DropDelegate {
    let canPlan: Bool
    @Binding var targeted: Bool
    @Binding var location: CGFloat?
    let onDrop: (String, CGFloat) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        canPlan && info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) {
        withAnimation(Motion.target) { targeted = true }
        location = info.location.y
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        location = info.location.y
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        withAnimation(Motion.target) { targeted = false }
        location = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let y = info.location.y
        withAnimation(Motion.target) { targeted = false }
        location = nil
        guard canPlan, let provider = info.itemProviders(for: [.plainText]).first else { return false }
        _ = provider.loadTransferable(type: String.self) { result in
            guard case .success(let token) = result else { return }
            DispatchQueue.main.async { onDrop(token, y) }
        }
        return true
    }
}


// MARK: - 시간표 밖으로 끌어내기

/// **일간 시간표 밖의 받는 자리들.** 시간표 안의 알약은 시스템 끌어다 놓기가 아니라 손 제스처로
/// 움직여서(15분 자석·요일 넘기기 없이 제자리 옮기기에 맞춰져 있다) 다른 판의 `dropDestination`이
/// 받지 못한다. 그래서 판들이 제 자리(창 좌표)를 여기 적어 두고, 알약이 손을 뗀 자리를 직접 대 본다.
@MainActor
@Observable
final class DayDragZones {
    enum Zone { case plan, backlog }

    var planFrame: CGRect = .zero
    var backlogFrame: CGRect = .zero
    /// 알약을 끄는 중 — 시간표 판을 오른쪽 판들 위로 올려 알약이 가려지지 않게 한다.
    var isDragging = false
    /// 지금 손 아래에 있는 받는 판.
    var hovering: Zone?

    func zone(at point: CGPoint) -> Zone? {
        if planFrame.insetBy(dx: -6, dy: -6).contains(point) { return .plan }
        if backlogFrame.insetBy(dx: -6, dy: -6).contains(point) { return .backlog }
        return nil
    }
}

extension View {
    /// 이 뷰의 창 좌표 자리를 알린다. 스크롤·크기 바뀜을 따라간다.
    func reportGlobalFrame(_ update: @escaping (CGRect) -> Void) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { update(proxy.frame(in: .global)) }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in update(frame) }
            }
        }
    }
}

/// 알약 아이콘 자리들. **관찰하지 않는 상자**다 — `@State` 딕셔너리에 바로 적으면 스크롤할 때마다
/// 모든 알약이 자리를 적고, 그때마다 하루 시간표 전체를 다시 그린다. 누른 순간에만 읽으면 되는 값이다.
final class GlyphFrames {
    var frames: [String: CGRect] = [:]
}


/// 표가 있을 때만 끌 수 있게 한다 (종일 한 알 — 앞날에서 이어져 온 막대는 못 끈다).
private struct OptionalDraggableToken: ViewModifier {
    let token: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let token { content.draggable(token) } else { content }
    }
}


// MARK: - 사람이 고른 열

/// 회사 같은 긴 일정 안에 든 것을 **1열(막대 위) / 2열(오른쪽)** 중 어디 둘지 사람이 고른 것.
///
/// 기기에만 남는다 (CloudKit 스키마를 건드리지 않는다 — 보는 모양일 뿐이다).
/// - 끼니·루틴은 날마다 같은 것이라 **날을 가리지 않는다** — 13시 식사를 한 번 1열로 두면 매일 1열.
/// - 계획 블록은 그날 하루짜리라 **날짜까지** 붙인다.
enum ColumnPin {
    static let storageKey = "dayColumn.pins"

    static func key(_ seg: TimeSegment, on date: Date) -> String {
        switch seg.source {
        case .quotaSession(let name, let index): return "q|\(name)|\(index)"
        case .fixedRoutine(let name): return "r|\(name)"
        default:
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            return "b|\(f.string(from: date))|\(seg.title)"
        }
    }

    static func load(_ raw: String) -> [String: Int] {
        guard let data = raw.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return map
    }

    static func set(_ raw: String, key: String, column: Int?) -> String {
        var map = load(raw)
        map[key] = column
        let data = (try? JSONEncoder().encode(map)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}


/// 겹친 일정을 몇 열로 세울지.
enum ColumnMode: String, CaseIterable, Identifiable {
    /// 회사 안에 혼자 선 것은 막대 위로, 글씨와 부딪치면 오른쪽에.
    case auto
    /// 가능한 좁게 — 겹치지 않는 한 모두 막대 위로. 회사 글씨는 빈 자리로 옮긴다.
    case compact
    /// 가능한 넓게 — 막대 위로 들이지 않는다. 겹친 것마다 제 열을 갖는다.
    case wide

    static let storageKey = "dayColumn.mode"
    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .auto: "열 자동"
        case .compact: "가능한 좁게"
        case .wide: "가능한 넓게"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "rectangle.split.2x1"
        case .compact: "rectangle.compress.vertical"
        case .wide: "rectangle.split.3x1"
        }
    }
}
