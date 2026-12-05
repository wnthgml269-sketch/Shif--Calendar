import SwiftUI

/// 일정 제목/메모로 찾기. 결과를 누르면 그 날짜로 이동합니다.
struct SearchView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onSelect: (Int) -> Void

    @State private var query = ""

    private var results: [CalEvent] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return store.data.events
            .filter { $0.title.lowercased().contains(q) || $0.memo.lowercased().contains(q) }
            .sorted { $0.startDay > $1.startDay }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("일정 제목이나 메모로 찾아보세요")
                        .foregroundColor(.secondary)
                } else if results.isEmpty {
                    Text("찾는 일정이 없어요")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(results) { ev in
                        Button {
                            onSelect(ev.startDay)
                            dismiss()
                        } label: {
                            row(ev)
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "일정 검색")
            .navigationTitle("검색")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    private func row(_ ev: CalEvent) -> some View {
        let cat = store.data.category(id: ev.categoryID)
        var sub = "\(DK.year(ev.startDay))년 \(DK.month(ev.startDay))월 \(DK.day(ev.startDay))일"
        if let p = ev.periodLabel { sub += " (" + p + ")" }
        if let r = ev.repeatLabel { sub += " · 🔁 " + r }
        return HStack(spacing: 10) {
            Circle().fill(Color(hex: cat?.colorHex ?? "#8E99A8")).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(ev.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                Text(sub)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }
}
