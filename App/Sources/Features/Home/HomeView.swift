import SwiftUI
import DesignSystem

struct HomeView: View {
    let shell: ShellModel
    private let streams = MockStreams.all
    @State private var currentID: LiveStream.ID?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(streams) { stream in
                    StreamPage(stream: stream)
                        .containerRelativeFrame(.horizontal)
                        .onTapGesture { shell.expand() }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $currentID)
        .onChange(of: currentID) { _, _ in shell.collapse() }
        .ignoresSafeArea()
    }
}

private struct StreamPage: View {
    let stream: LiveStream

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color(hue: stream.hue, saturation: 0.45, brightness: 0.30)
            VStack(alignment: .leading, spacing: GakiSpacing.s) {
                HStack(spacing: GakiSpacing.s) {
                    LiveBadge()
                    Text("\(stream.viewers.formatted()) watching")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Text(stream.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(stream.creator)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, GakiSpacing.l)
            .padding(.bottom, 130)
        }
        .accessibilityElement(children: .combine)
    }
}
