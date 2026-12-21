import SwiftUI

/// A single selection shared with the timeline's category filter.
struct CategoryStrip: View {
    @Binding var selection: RecordCategory?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(nil)
                    ForEach(RecordCategory.allCases, id: \.self) { category in chip(category) }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection, initial: true) {
                proxy.scrollTo(selection?.rawValue ?? "all")
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ category: RecordCategory?) -> some View {
        let selected = selection == category
        return Button { selection = category } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark" : category?.symbol ?? "square.grid.2x2")
                if let category { Text(category.title) } else { Text("All") }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .foregroundStyle(selected ? Color.white : .primary)
            .background(selected ? MediStyle.deep : Color(uiColor: .secondarySystemGroupedBackground), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(category?.rawValue ?? "all")
    }
}
