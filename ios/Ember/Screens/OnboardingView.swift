import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var page: Int? = 0
    @State private var progress = 0.0

    private struct Page {
        let palette: Palette
        let scene: Artwork.Scene
        let title: String
        let text: String
    }

    private let pages = [
        Page(palette: .cherry, scene: .matches, title: "Approve with a tap",
             text: "Your keys stay on your Burner. Nothing gets signed until you hold the card to your iPhone."),
        Page(palette: .mandarin, scene: .inspect, title: "Know what you're signing",
             text: "Ember turns each request into plain words, and warns you when something looks risky."),
        Page(palette: .galaxy, scene: .card(Color(hex: 0xFFD85C)), title: "Bring your Burner",
             text: "Hold it flat against the top of your iPhone. We'll read its name, colour and public address."),
    ]

    private var isLast: Bool { page == pages.count - 1 }

    private var palette: Palette {
        let clamped = min(max(progress, 0), Double(pages.count - 1))
        let index = min(Int(clamped), pages.count - 2)
        return pages[index].palette.mixed(with: pages[index + 1].palette, by: clamped - Double(index))
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    pageView(pages[index])
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        .onScrollGeometryChange(for: Double.self) { geometry in
            geometry.containerSize.width > 0 ? geometry.contentOffset.x / geometry.containerSize.width : 0
        } action: { _, value in
            progress = value
        }
        .background { World(palette: palette) }
        .safeAreaInset(edge: .bottom) { controls }
        .foregroundStyle(.white)
        .sensoryFeedback(.selection, trigger: page)
    }

    private func pageView(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Artwork(scene: page.scene)
                .frame(maxWidth: 360, maxHeight: 360)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scrollTransition(axis: .horizontal) { content, phase in
                    content
                        .offset(x: phase.value * 90)
                        .rotationEffect(.degrees(phase.value * 10))
                        .scaleEffect(1 - abs(phase.value) * 0.2)
                }
            Text(page.title)
                .font(.allo(.largeTitle, .bold))
                .tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
            Text(page.text).font(.allo(.body))
        }
        .fixedSize(horizontal: false, vertical: false)
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let notice = model.notice { NoticeView(notice: notice).transition(.scale(scale: 0.95).combined(with: .opacity)) }
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(page == index ? 1 : 0.4))
                        .frame(width: page == index ? 26 : 8, height: 8)
                }
            }
            .padding(.bottom, 8)
            .accessibilityHidden(true)

            Button(isLast ? "Connect Burner" : "Continue") {
                if isLast {
                    Task { if await model.connect() { model.finishOnboarding() } }
                } else {
                    page = (page ?? 0) + 1
                }
            }
            .buttonStyle(PrimaryButtonStyle(palette: palette))
            .disabled(model.isBusy)

            Button(isLast ? "Look around first" : "Skip") {
                if isLast { model.finishOnboarding() } else { page = pages.count - 1 }
            }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, 28)
        .animation(.spring(duration: 0.4, bounce: 0.25), value: page)
        .animation(.spring(duration: 0.4, bounce: 0.25), value: model.notice)
    }
}
