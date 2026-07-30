import SwiftUI
import SwiftData

struct RoutineRow: View {
    let routine: Routine
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .frame(width: 32, height: 32)
                Image(systemName: routine.iconName)
                    .foregroundStyle(.secondary)
                    .font(.system(size: 14))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name)
                    .font(.body.weight(.medium))
                Text(routine.scheduleDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                if routine.kind == .fixed {
                    Text(String(format: "%.1fh/일", routine.durationHours))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                }
                Text(String(format: "%.1fh/주", routine.totalWeeklyHours))
                    .font(routine.kind == .fixed ? .caption : .callout)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            if hovering {
                Button { onEdit() } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.borderless)
                Button(role: .destructive) { onDelete() } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.12), lineWidth: 0.5))
        .draggable("routine:\(routine.name)")
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onEdit() }
    }
}

struct RoutineEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let existing: Routine?

    @State private var name: String = ""
    @State private var iconName: String = "calendar"
    @State private var kind: RoutineKind = .fixed
    @State private var selectedDays: Set<DayOfWeek> = []
    @State private var startHour: Double = 7
    @State private var durationHours: Double = 1
    @State private var weeklyHours: Double = 4

    private let iconOptions: [String] = [
        "moon.fill", "fork.knife", "figure.run", "figure.walk", "figure.strengthtraining.traditional",
        "bed.double.fill", "cup.and.saucer.fill", "book.fill", "person.2.fill",
        "heart.fill", "calendar", "briefcase.fill", "house.fill"
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(existing == nil ? "루틴 추가" : "루틴 편집")
                    .font(.title3.weight(.medium))
                Spacer()
            }
            .padding(20)

            Divider()

            Form {
                Section("기본") {
                    TextField("이름", text: $name, prompt: Text("예: 수면, 식사, 운동"))
                    iconPicker
                }

                Section("스케줄 방식") {
                    Picker("방식", selection: $kind) {
                        ForEach(RoutineKind.allCases) { k in
                            Text(k.label).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if kind == .fixed {
                    Section("요일") {
                        HStack(spacing: 6) {
                            ForEach(DayOfWeek.allCases) { day in
                                DayToggle(
                                    label: day.shortLabel,
                                    isOn: selectedDays.contains(day)
                                ) {
                                    if selectedDays.contains(day) { selectedDays.remove(day) }
                                    else { selectedDays.insert(day) }
                                }
                            }
                        }
                    }
                    Section("시간") {
                        HStack {
                            Text("시작")
                            Spacer()
                            TimeStepper(value: $startHour, range: 0...24, step: 0.5)
                        }
                        HStack {
                            Text("길이 (h)")
                            Spacer()
                            TextField("", value: $durationHours, format: .number.precision(.fractionLength(0...2)))
                                .frame(width: 80)
                                .multilineTextAlignment(.trailing)
                        }
                        HStack {
                            Text("주간 합계")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f h", Double(selectedDays.count) * durationHours))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                } else {
                    Section("주간 쿼터") {
                        HStack {
                            Text("주 (h)")
                            Spacer()
                            TextField("", value: $weeklyHours, format: .number.precision(.fractionLength(0...2)))
                                .frame(width: 100)
                                .multilineTextAlignment(.trailing)
                        }
                        Text("정확한 요일/시간 없이 주 단위로만 추적. 자유 시간 계산에는 그대로 반영돼.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if existing != nil {
                    Button(role: .destructive) {
                        if let existing { context.delete(existing); try? context.save() }
                        dismiss()
                    } label: {
                        Text("삭제")
                    }
                }
                Spacer()
                Button("취소") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("저장") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!isValid)
            }
            .padding(20)
        }
        .onAppear { loadExisting() }
    }

    private var iconPicker: some View {
        HStack(spacing: 6) {
            Text("아이콘")
            Spacer()
            Picker("", selection: $iconName) {
                ForEach(iconOptions, id: \.self) { name in
                    HStack {
                        Image(systemName: name)
                        Text(name)
                    }
                    .tag(name)
                }
            }
            .labelsHidden()
            .frame(maxWidth: 200)
        }
    }

    private var isValid: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if kind == .fixed { return !selectedDays.isEmpty && durationHours > 0 }
        return weeklyHours > 0
    }

    private func loadExisting() {
        guard let existing else { return }
        name = existing.name
        iconName = existing.iconName
        kind = existing.kind
        selectedDays = existing.selectedDays
        startHour = existing.startHour
        durationHours = existing.durationHours
        weeklyHours = existing.weeklyHours
    }

    private func save() {
        let mask = selectedDays.reduce(0) { $0 | (1 << $1.rawValue) }
        if let existing {
            existing.name = name
            existing.iconName = iconName
            existing.kind = kind
            existing.dayMask = mask
            existing.startHour = startHour
            existing.durationHours = durationHours
            existing.weeklyHours = weeklyHours
        } else {
            let r = Routine(
                name: name,
                iconName: iconName,
                kind: kind,
                dayMask: mask,
                startHour: startHour,
                durationHours: durationHours,
                weeklyHours: weeklyHours,
                sortIndex: Int(Date().timeIntervalSince1970)
            )
            context.insert(r)
        }
        try? context.save()
        dismiss()
    }
}

private struct DayToggle: View {
    let label: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.callout.weight(.medium))
                .frame(width: 36, height: 32)
                .background(
                    isOn ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 6)
                )
                .foregroundStyle(isOn ? Color.accentColor : .primary)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isOn ? Color.accentColor.opacity(0.5) : Color.secondary.opacity(0.2), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct TimeStepper: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        HStack(spacing: 4) {
            Text(formatHour(value))
                .monospacedDigit()
                .frame(width: 60, alignment: .trailing)
            Stepper("", value: $value, in: range, step: step)
                .labelsHidden()
        }
    }
}
