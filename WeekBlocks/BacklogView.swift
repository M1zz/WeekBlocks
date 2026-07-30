import SwiftUI
import SwiftData

struct BacklogSection: View {
    @Environment(\.modelContext) private var context

    let items: [BacklogItem]

    @Query(sort: [SortDescriptor(\BacklogCategory.sortIndex), SortDescriptor(\BacklogCategory.createdAt)])
    private var categories: [BacklogCategory]

    @AppStorage("didSeedBacklogCategories") private var didSeedCategories = false

    @State private var newTitle = ""
    @State private var newDuration: Double = 1
    @State private var newCategoryID: String? = nil
    @State private var filterCategoryID: String? = nil   // nil = 전체
    @State private var showingCategoryManager = false
    @FocusState private var isAddFocused: Bool

    private var filteredItems: [BacklogItem] {
        guard let f = filterCategoryID else { return items }
        return items.filter { $0.categoryID == f }
    }

    private func category(for id: String?) -> BacklogCategory? {
        guard let id else { return nil }
        return categories.first { $0.uuid == id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("백로그 — 이번 주에 할 것들", systemImage: "tray.full")
                    .font(.headline)
                if !items.isEmpty {
                    Text("(\(filteredItems.count))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingCategoryManager = true
                } label: {
                    Label("카테고리 관리", systemImage: "tag")
                }
                .buttonStyle(.borderless)
            }

            // 카테고리 필터 칩
            if !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        FilterChip(
                            label: "전체",
                            color: .secondary,
                            icon: "square.grid.2x2",
                            selected: filterCategoryID == nil
                        ) { filterCategoryID = nil }

                        ForEach(categories) { c in
                            FilterChip(
                                label: c.name,
                                color: c.displayColor,
                                icon: c.iconName,
                                selected: filterCategoryID == c.uuid
                            ) {
                                filterCategoryID = (filterCategoryID == c.uuid) ? nil : c.uuid
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            if filteredItems.isEmpty {
                Text(items.isEmpty
                     ? "할 일을 추가하고 아래 주간 계획으로 드래그하면 돼. 아래 추천을 눌러 바로 시작해도 좋아."
                     : "이 카테고리엔 아직 할 일이 없어.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else {
                LazyVStack(spacing: 5) {
                    ForEach(filteredItems) { item in
                        BacklogItemRow(
                            item: item,
                            categories: categories,
                            onDelete: {
                                context.delete(item)
                                try? context.save()
                            },
                            onSetCategory: { id in
                                item.categoryID = id
                                try? context.save()
                            }
                        )
                    }
                }
            }

            // Suggestion chips — 백지에서 시작하지 않도록 한 번 탭으로 추가
            if !availableSuggestions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(items.isEmpty ? "이런 걸 자주 적어 — 눌러서 추가" : "추천")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 130), spacing: 6)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(availableSuggestions, id: \.title) { s in
                            SuggestionChip(suggestion: s) { addSuggestion(s) }
                        }
                    }
                }
                .padding(.top, 2)
            }

            // Quick-add bar
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                TextField("할 일 추가...", text: $newTitle)
                    .focused($isAddFocused)
                    .onSubmit { addItem() }

                if !categories.isEmpty {
                    categoryPicker
                }

                HStack(spacing: 2) {
                    TextField("", value: $newDuration, format: .number.precision(.fractionLength(0...1)))
                        .frame(width: 36)
                        .multilineTextAlignment(.trailing)
                    Text("h")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Button("추가", action: addItem)
                    .buttonStyle(.borderless)
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        }
        .task { seedCategoriesIfNeeded() }
        .onChange(of: filterCategoryID) { _, newValue in
            // 특정 카테고리로 필터링하면 새 항목도 그 카테고리로 들어가게
            newCategoryID = newValue
        }
        .sheet(isPresented: $showingCategoryManager) {
            CategoryManagerView()
                .frame(minWidth: 440, minHeight: 460)
        }
    }

    private var categoryPicker: some View {
        let current = category(for: newCategoryID)
        return Menu {
            Button {
                newCategoryID = nil
            } label: {
                Label("미분류", systemImage: newCategoryID == nil ? "checkmark" : "circle")
            }
            Divider()
            ForEach(categories) { c in
                Button {
                    newCategoryID = c.uuid
                } label: {
                    Label(c.name, systemImage: newCategoryID == c.uuid ? "checkmark" : c.iconName)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(current?.displayColor ?? Color.secondary.opacity(0.4))
                    .frame(width: 8, height: 8)
                Text(current?.name ?? "미분류")
                    .font(.system(size: 12))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func addItem() {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        let maxIndex = items.map(\.sortIndex).max() ?? -1
        context.insert(BacklogItem(title: t, durationHours: newDuration, sortIndex: maxIndex + 1, categoryID: newCategoryID))
        try? context.save()
        newTitle = ""
        newDuration = 1
        isAddFocused = true
    }

    // MARK: Suggestions

    /// 백지에서 시작하지 않도록 자주 쓰는 할 일 후보
    private static let allSuggestions: [TaskSuggestion] = [
        TaskSuggestion(icon: "book", title: "책 1챕터 읽기", hours: 1),
        TaskSuggestion(icon: "figure.run", title: "운동 3회", hours: 3),
        TaskSuggestion(icon: "doc.text", title: "주간 보고서 작성", hours: 2),
        TaskSuggestion(icon: "envelope", title: "밀린 메일 정리", hours: 0.5),
        TaskSuggestion(icon: "cart", title: "장보기", hours: 1),
        TaskSuggestion(icon: "sparkles", title: "집 정리·청소", hours: 1.5),
        TaskSuggestion(icon: "brain.head.profile", title: "새 기술 공부", hours: 2),
        TaskSuggestion(icon: "phone", title: "가족·지인 연락", hours: 0.5),
        TaskSuggestion(icon: "creditcard", title: "가계부 정리", hours: 0.5),
        TaskSuggestion(icon: "calendar", title: "다음 주 계획 세우기", hours: 1),
    ]

    private var availableSuggestions: [TaskSuggestion] {
        let existing = Set(items.map { $0.title })
        return Self.allSuggestions.filter { !existing.contains($0.title) }
    }

    private func addSuggestion(_ s: TaskSuggestion) {
        let maxIndex = items.map(\.sortIndex).max() ?? -1
        context.insert(BacklogItem(title: s.title, durationHours: s.hours, sortIndex: maxIndex + 1, categoryID: newCategoryID))
        try? context.save()
    }

    private func seedCategoriesIfNeeded() {
        guard !didSeedCategories, categories.isEmpty else { return }
        didSeedCategories = true
        let defaults: [(String, String, String)] = [
            ("업무", "blue", "briefcase"),
            ("개인", "green", "person"),
            ("건강", "orange", "heart"),
            ("학습", "purple", "book"),
        ]
        for (i, d) in defaults.enumerated() {
            context.insert(BacklogCategory(name: d.0, colorName: d.1, iconName: d.2, sortIndex: i))
        }
        try? context.save()
    }
}

struct FilterChip: View {
    let label: String
    let color: Color
    let icon: String
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(label)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                color.opacity(selected ? 0.22 : 0.0),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(color.opacity(selected ? 0.55 : 0.25), lineWidth: selected ? 1 : 0.5)
            )
            .foregroundStyle(selected ? color : .secondary)
        }
        .buttonStyle(.plain)
    }
}

struct BacklogItemRow: View {
    let item: BacklogItem
    let categories: [BacklogCategory]
    let onDelete: () -> Void
    let onSetCategory: (String?) -> Void

    @State private var isHovering = false

    private var category: BacklogCategory? {
        categories.first { $0.uuid == item.categoryID }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            if let category {
                HStack(spacing: 4) {
                    Circle()
                        .fill(category.displayColor)
                        .frame(width: 7, height: 7)
                    Text(category.name)
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(category.displayColor.opacity(0.12), in: Capsule())
                .foregroundStyle(category.displayColor)
            }

            Text(item.title)
                .font(.system(size: 13))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(String(format: "%.1fh", item.durationHours))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .opacity(isHovering ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.15), lineWidth: 0.5)
        )
        .draggable(item.dragToken)
        .onHover { isHovering = $0 }
        .contextMenu {
            Menu("카테고리 지정") {
                Button {
                    onSetCategory(nil)
                } label: {
                    Label("미분류", systemImage: item.categoryID == nil ? "checkmark" : "circle")
                }
                Divider()
                ForEach(categories) { c in
                    Button {
                        onSetCategory(c.uuid)
                    } label: {
                        Label(c.name, systemImage: item.categoryID == c.uuid ? "checkmark" : c.iconName)
                    }
                }
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("삭제", systemImage: "trash")
            }
        }
    }
}

struct TaskSuggestion {
    let icon: String
    let title: String
    let hours: Double
}

struct SuggestionChip: View {
    let suggestion: TaskSuggestion
    let onTap: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 5) {
                Image(systemName: suggestion.icon)
                    .font(.system(size: 10))
                Text(suggestion.title)
                    .font(.system(size: 12))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: "plus")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.6)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.accentColor.opacity(hovering ? 0.16 : 0.08),
                in: Capsule()
            )
            .overlay(Capsule().stroke(Color.accentColor.opacity(0.25), lineWidth: 0.5))
            .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("백로그에 '\(suggestion.title)' 추가 (\(String(format: "%.1fh", suggestion.hours)))")
    }
}

// MARK: - Category Manager

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [SortDescriptor(\BacklogCategory.sortIndex), SortDescriptor(\BacklogCategory.createdAt)])
    private var categories: [BacklogCategory]
    @Query private var allItems: [BacklogItem]

    @State private var newName = ""
    @State private var newColor = "blue"
    @State private var newIcon = "tag"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("카테고리 관리")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("완료") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            Divider()

            if categories.isEmpty {
                Spacer()
                Text("아직 카테고리가 없어. 아래에서 추가해봐.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(categories) { c in
                            CategoryEditRow(category: c) {
                                deleteCategory(c)
                            }
                        }
                    }
                    .padding()
                }
            }

            Divider()

            // 새 카테고리 추가
            HStack(spacing: 8) {
                ColorPickerMenu(colorName: $newColor)
                IconPickerMenu(iconName: $newIcon, colorName: $newColor)
                TextField("새 카테고리 이름", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addCategory)
                Button("추가", action: addCategory)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
    }

    private func addCategory() {
        let t = newName.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        let maxIndex = categories.map(\.sortIndex).max() ?? -1
        context.insert(BacklogCategory(name: t, colorName: newColor, iconName: newIcon, sortIndex: maxIndex + 1))
        try? context.save()
        newName = ""
        newColor = "blue"
        newIcon = "tag"
    }

    private func deleteCategory(_ c: BacklogCategory) {
        // 이 카테고리를 쓰던 항목은 미분류로 되돌림
        for item in allItems where item.categoryID == c.uuid {
            item.categoryID = nil
        }
        context.delete(c)
        try? context.save()
    }
}

struct CategoryEditRow: View {
    @Bindable var category: BacklogCategory
    @Environment(\.modelContext) private var context
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ColorPickerMenu(colorName: $category.colorName)
                .onChange(of: category.colorName) { _, _ in try? context.save() }
            IconPickerMenu(iconName: $category.iconName, colorName: $category.colorName)
                .onChange(of: category.iconName) { _, _ in try? context.save() }

            TextField("이름", text: $category.name)
                .textFieldStyle(.roundedBorder)
                .onChange(of: category.name) { _, _ in try? context.save() }

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ColorPickerMenu: View {
    @Binding var colorName: String

    var body: some View {
        Menu {
            ForEach(routineColorOptions, id: \.name) { opt in
                Button {
                    colorName = opt.name
                } label: {
                    Label(opt.name, systemImage: colorName == opt.name ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        } label: {
            Circle()
                .fill(paletteColor(colorName))
                .frame(width: 16, height: 16)
                .overlay(Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 0.5))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("색상 선택")
    }
}

struct IconPickerMenu: View {
    @Binding var iconName: String
    @Binding var colorName: String

    var body: some View {
        Menu {
            ForEach(categoryIconOptions, id: \.self) { icon in
                Button {
                    iconName = icon
                } label: {
                    Label(icon, systemImage: icon)
                }
            }
        } label: {
            Image(systemName: iconName)
                .font(.system(size: 13))
                .foregroundStyle(paletteColor(colorName))
                .frame(width: 20, height: 16)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("아이콘 선택")
    }
}
