import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Routine.sortIndex)]) private var routines: [Routine]
    @Query private var allBlocks: [PlanBlock]
    @Query(sort: [SortDescriptor(\BacklogItem.sortIndex), SortDescriptor(\BacklogItem.createdAt)])
    private var backlogItems: [BacklogItem]
    @Query private var allOccurrences: [RoutineOccurrence]

    @State private var selectedWeek: Date = .currentWeekStart
    @State private var blockSheet: BlockSheetContext?
    @State private var routineSheet: RoutineSheetContext?
    @State private var routineDetailSheet: Routine?
    @State private var showingReflection = false
    @State private var didSeed = false

    private var weekBlocks: [PlanBlock] {
        let cal = Calendar(identifier: .iso8601)
        return allBlocks.filter { cal.isDate($0.weekStartDate, inSameDayAs: selectedWeek) }
    }

    private var routineHours: Double {
        routines.reduce(0) { $0 + $1.totalWeeklyHours }
    }

    private var plannedHours: Double {
        weekBlocks.reduce(0) { $0 + $1.durationHours }
    }

    private var freeHours: Double {
        max(0, 168 - routineHours)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                weekHeader
                VStack(alignment: .leading, spacing: 10) {
                    metricsRow
                    WeekBarChart(routineHours: routineHours, plannedHours: plannedHours)
                }
                weekGridSection
                BacklogSection(items: backlogItems)
                routinesSection
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 980, minHeight: 700)
        .navigationTitle("WeekBlocks")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingReflection = true
                } label: {
                    Label("회고", systemImage: "checklist")
                }
            }
        }
        .sheet(item: $blockSheet) { ctx in
            BlockEditorView(
                existing: ctx.block,
                day: ctx.day,
                weekStart: selectedWeek
            )
            .frame(minWidth: 520, minHeight: 540)
        }
        .sheet(item: $routineSheet) { ctx in
            RoutineEditorView(existing: ctx.routine)
                .frame(minWidth: 520, minHeight: 480)
        }
        .sheet(isPresented: $showingReflection) {
            ReflectionView(weekStart: selectedWeek)
                .frame(minWidth: 640, minHeight: 600)
        }
        .sheet(item: $routineDetailSheet) { routine in
            RoutineDetailView(routine: routine)
                .frame(minWidth: 560, minHeight: 520)
        }
        .task {
            if !didSeed {
                didSeed = true
                seedDefaultsIfNeeded()
            }
            seedOccurrencesIfNeeded(for: selectedWeek)
        }
        .onChange(of: selectedWeek) { _, newWeek in
            seedOccurrencesIfNeeded(for: newWeek)
        }
    }

    // MARK: subviews

    private var weekHeader: some View {
        HStack(spacing: 14) {
            Button { shiftWeek(by: -1) } label: {
                Image(systemName: "chevron.left").font(.title3.weight(.semibold))
            }
            .buttonStyle(.borderless)

            VStack(alignment: .leading, spacing: 2) {
                Text(weekRangeString)
                    .font(.system(size: 30, weight: .bold))
                    .monospacedDigit()
                Text(weekSubtitle)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(weekOffset == 0 ? Color.accentColor : .secondary)
            }
            .frame(minWidth: 280, alignment: .leading)

            Button { shiftWeek(by: 1) } label: {
                Image(systemName: "chevron.right").font(.title3.weight(.semibold))
            }
            .buttonStyle(.borderless)

            if weekOffset != 0 {
                Button("이번 주로") { selectedWeek = .currentWeekStart }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            Spacer()
        }
    }

    private var weekRangeString: String {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: selectedWeek) ?? selectedWeek
        let f = DateFormatter()
        f.dateFormat = "M월 d일"
        return "\(f.string(from: selectedWeek)) – \(f.string(from: end))"
    }

    /// 현재 주 기준 선택된 주의 상대 위치 (0 = 이번 주, +1 = 다음 주 …)
    private var weekOffset: Int {
        let cal = Calendar(identifier: .iso8601)
        let days = cal.dateComponents([.day], from: .currentWeekStart, to: selectedWeek).day ?? 0
        return Int((Double(days) / 7).rounded())
    }

    private var weekSubtitle: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy년"
        let year = f.string(from: selectedWeek)
        let rel: String
        switch weekOffset {
        case 0: rel = "이번 주"
        case 1: rel = "다음 주"
        case -1: rel = "지난 주"
        case let n where n > 0: rel = "\(n)주 후"
        default: rel = "\(-weekOffset)주 전"
        }
        return "\(year) · \(rel)"
    }

    private func dayDate(_ day: DayOfWeek) -> Date {
        Calendar(identifier: .iso8601)
            .date(byAdding: .day, value: day.rawValue, to: selectedWeek) ?? selectedWeek
    }

    private var metricsRow: some View {
        HStack(spacing: 12) {
            MetricCard(label: "한 주", value: "168", unit: "h")
            MetricCard(label: "고정 루틴", value: String(format: "%.1f", routineHours), unit: "h")
            MetricCard(
                label: "남은 자유 시간",
                value: String(format: "%.1f", freeHours),
                unit: "h",
                tint: .accentColor
            )
            MetricCard(
                label: "이번 주 계획됨",
                value: String(format: "%.1f", plannedHours),
                unit: "h",
                tint: plannedHours > freeHours ? .red : .primary,
                subtitle: plannedHours > freeHours
                    ? "자유 시간 초과 \(String(format: "%.1f", plannedHours - freeHours))h"
                    : "여유 \(String(format: "%.1f", freeHours - plannedHours))h"
            )
        }
    }

    private var routinesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("고정 루틴 — 협상 불가능", systemImage: "lock")
                    .font(.headline)
                Spacer()
                Button {
                    routineSheet = RoutineSheetContext(routine: nil)
                } label: {
                    Label("루틴 추가", systemImage: "plus")
                }
                .buttonStyle(.borderless)
            }

            if routines.isEmpty {
                ContentUnavailableView(
                    "루틴이 없어",
                    systemImage: "lock.open",
                    description: Text("수면 · 식사 · 운동 같이 협상 불가능한 시간을 먼저 박아두자.")
                )
                .frame(minHeight: 120)
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(routines) { routine in
                        RoutineRow(
                            routine: routine,
                            onEdit: { routineSheet = RoutineSheetContext(routine: routine) },
                            onDelete: {
                                context.delete(routine)
                                try? context.save()
                            }
                        )
                    }
                }
            }
        }
    }

    private var weekGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("이번 주 계획", systemImage: "calendar")
                    .font(.headline)
                Spacer()
                Legend()
            }

            HStack(alignment: .top, spacing: 8) {
                ForEach(DayOfWeek.allCases) { day in
                    DayColumn(
                        day: day,
                        date: dayDate(day),
                        routines: {
                            let names = Set(allOccurrences
                                .filter { occ in
                                    occ.day == day &&
                                    Calendar(identifier: .iso8601).isDate(occ.weekStartDate, inSameDayAs: selectedWeek)
                                }
                                .map(\.routineName))
                            return routines
                                .filter { $0.kind == .fixed && names.contains($0.name) }
                                .sorted { $0.durationHours > $1.durationHours }
                        }(),
                        blocks: weekBlocks.filter { $0.day == day }.sorted { $0.durationHours > $1.durationHours },
                        onAdd: {
                            blockSheet = BlockSheetContext(day: day, block: nil)
                        },
                        onEdit: { block in
                            blockSheet = BlockSheetContext(day: day, block: block)
                        },
                        onEditRoutine: { routine in
                            routineDetailSheet = routine
                        },
                        onDropBacklog: { token in
                            dropBacklogItem(token: token, day: day)
                        }
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
    }

    // MARK: helpers

    private func seedOccurrencesIfNeeded(for week: Date) {
        let cal = Calendar(identifier: .iso8601)
        let lastWeek = cal.date(byAdding: .day, value: -7, to: week)!

        let thisWeekNames = Set(allOccurrences
            .filter { cal.isDate($0.weekStartDate, inSameDayAs: week) }
            .map(\.routineName))

        for routine in routines where routine.kind == .fixed {
            guard !thisWeekNames.contains(routine.name) else { continue }

            let lastWeekOccs = allOccurrences.filter {
                $0.routineName == routine.name &&
                cal.isDate($0.weekStartDate, inSameDayAs: lastWeek)
            }

            if lastWeekOccs.isEmpty {
                // 최초: dayMask 기반 자동 배치
                for day in routine.selectedDays {
                    context.insert(RoutineOccurrence(
                        routineName: routine.name,
                        day: day,
                        weekStartDate: week
                    ))
                }
            } else {
                // 지난주 배치 그대로 복사
                for occ in lastWeekOccs {
                    context.insert(RoutineOccurrence(
                        routineName: routine.name,
                        day: occ.day,
                        weekStartDate: week
                    ))
                }
            }
        }
        try? context.save()
    }

    private func dropBacklogItem(token: String, day: DayOfWeek) {
        if token.hasPrefix("routine:") {
            let name = String(token.dropFirst("routine:".count))
            guard let routine = routines.first(where: { $0.name == name }) else { return }
            let block = PlanBlock(
                day: day,
                timeBand: timeBand(for: routine.kind == .fixed ? routine.startHour : 12),
                durationHours: routine.kind == .fixed ? routine.durationHours : 1,
                title: routine.name,
                successCriteria: "",
                deliverable: "",
                weekStartDate: selectedWeek,
                concreteVerified: false
            )
            context.insert(block)
        } else {
            guard let item = backlogItems.first(where: { $0.dragToken == token }) else { return }
            let block = PlanBlock(
                day: day,
                timeBand: .afternoon,
                durationHours: item.durationHours,
                title: item.title,
                successCriteria: "",
                deliverable: "",
                weekStartDate: selectedWeek,
                concreteVerified: false
            )
            context.insert(block)
            context.delete(item)
        }
        try? context.save()
    }

    private func timeBand(for startHour: Double) -> TimeBand {
        switch startHour {
        case 6..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<23: return .evening
        default: return .night
        }
    }

    private func shiftWeek(by weeks: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: weeks * 7, to: selectedWeek) {
            selectedWeek = next.weekStart()
        }
    }

    private func seedDefaultsIfNeeded() {
        guard routines.isEmpty else { return }
        let defaults: [Routine] = [
            Routine(name: "수면", iconName: "moon.fill", kind: .fixed, colorName: "indigo",
                    dayMask: 0b1111111, startHour: 23, durationHours: 8, sortIndex: 0),
            Routine(name: "식사", iconName: "fork.knife", kind: .quota, colorName: "green",
                    weeklyHours: 17.5, sortIndex: 1),
            Routine(name: "운동", iconName: "figure.run", kind: .fixed, colorName: "orange",
                    dayMask: 0b0110101, startHour: 7.5, durationHours: 1, sortIndex: 2),
        ]
        for r in defaults { context.insert(r) }
        try? context.save()
    }
}

// MARK: Sheet contexts

struct BlockSheetContext: Identifiable {
    let id = UUID()
    let day: DayOfWeek
    let block: PlanBlock?
}

struct RoutineSheetContext: Identifiable {
    let id = UUID()
    let routine: Routine?
}

// MARK: Components

struct MetricCard: View {
    let label: String
    let value: String
    let unit: String
    var tint: Color = .primary
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                Text(unit)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct WeekBarChart: View {
    let routineHours: Double
    let plannedHours: Double

    private let total = 168.0
    private var isOverPlanned: Bool { plannedHours > total - routineHours }
    private var clampedPlanned: Double { min(plannedHours, max(0, total - routineHours)) }
    private var freeRemaining: Double { max(0, total - routineHours - clampedPlanned) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 1) {
                    if routineHours > 0 {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.45))
                            .frame(width: barWidth(geo.size.width, routineHours))
                    }
                    if clampedPlanned > 0 {
                        Rectangle()
                            .fill(isOverPlanned ? Color.red.opacity(0.7) : Color.accentColor.opacity(0.8))
                            .frame(width: barWidth(geo.size.width, clampedPlanned))
                    }
                    Rectangle()
                        .fill(Color.primary.opacity(0.05))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 18)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.15), lineWidth: 0.5))

            HStack(spacing: 20) {
                barLegend(color: .secondary.opacity(0.6), label: "루틴", hours: routineHours)
                barLegend(color: isOverPlanned ? .red : .accentColor, label: "계획", hours: plannedHours)
                barLegend(color: .secondary.opacity(0.3), label: "남은 자유", hours: freeRemaining)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func barWidth(_ totalWidth: CGFloat, _ hours: Double) -> CGFloat {
        CGFloat(hours / total) * totalWidth
    }

    private func barLegend(color: Color, label: String, hours: Double) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
            Text("\(label) \(String(format: "%.0f", hours))h")
        }
    }
}

struct Legend: View {
    var body: some View {
        HStack(spacing: 14) {
            legendDot(color: .accentColor, label: "구체적 블록")
            legendDot(color: .orange, label: "아직 추상적")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color.opacity(0.25))
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(color.opacity(0.5), lineWidth: 0.5))
                .frame(width: 10, height: 10)
            Text(label)
        }
    }
}
