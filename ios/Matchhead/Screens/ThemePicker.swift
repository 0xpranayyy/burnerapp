import SwiftUI

/// Swipe through living previews. The one in the middle is the one you get.
struct ThemePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Theme.ID?

    private var theme: Theme { Theme.named(shown ?? model.theme.id) }

    var body: some View {
        NavigationStack {
            VStack(spacing: Metrics.section) {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 14) {
                        ForEach(Theme.all) { theme in
                            preview(theme)
                                .containerRelativeFrame(.horizontal) { width, _ in width * 0.88 }
                                .scrollTransition { content, phase in
                                    content.scaleEffect(phase.isIdentity ? 1 : 0.9).opacity(phase.isIdentity ? 1 : 0.7)
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $shown, anchor: .center)
                .scrollIndicators(.hidden)
                .safeAreaPadding(.horizontal, 40)
                .sensoryFeedback(.selection, trigger: shown)

                HStack(spacing: 7) {
                    ForEach(Theme.all) { item in
                        Capsule()
                            .fill(item == theme ? AnyShapeStyle(item.tint) : AnyShapeStyle(.quaternary))
                            .frame(width: item == theme ? 22 : 7, height: 7)
                    }
                }
                .animation(.spring(duration: 0.35, bounce: 0.3), value: theme)
                .accessibilityHidden(true)

                Button(theme == model.theme ? "Using \(theme.name)" : "Use \(theme.name)") {
                    model.use(theme)
                    Haptics.shared.flare()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle(palette: theme.button))
                .animation(.easeInOut(duration: 0.3), value: theme)
                .padding(.horizontal, Metrics.stage)
            }
            .padding(.vertical, 8)
            .background { theme.page.ignoresSafeArea() }
            .animation(.easeInOut(duration: 0.35), value: theme)
            .navigationTitle("Themes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .onAppear { shown = model.theme.id }
        .task { await SceneArt.shared.warm(Theme.all) }
    }

    private func preview(_ item: Theme) -> some View {
        // Only the one being looked at moves, which keeps swiping smooth.
        ThemeScene(theme: item, isAnimated: item == theme)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.custom(Allo.name(.bold, display: true), size: 34, relativeTo: .largeTitle)).tracking(-0.8)
                    Text(item.line).prose(.subheadline).foregroundStyle(item.quiet).lineLimit(2)
                }
                .foregroundStyle(.white)
                .padding(20)
            }
            .overlay { RoundedRectangle(cornerRadius: Metrics.heroRadius).strokeBorder(.white.opacity(0.16)) }
            .clipShape(.rect(cornerRadius: Metrics.heroRadius))
            .aspectRatio(0.58, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel("\(item.name). \(item.line)")
            .accessibilityAddTraits(item == model.theme ? .isSelected : [])
    }
}
