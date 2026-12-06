import SwiftUI
import DesignSystem

struct StudioView: View {
    let auth: AuthModel

    var body: some View {
        if let uid = auth.uid, auth.isSignedIn {
            ScrollView {
                VStack(alignment: .leading, spacing: GakiSpacing.l) {
                    Text("Studio").font(.largeTitle.weight(.bold))
                    card(title: "Broadcast room", value: "stream_\(uid)",
                         footnote: "Your private room. Desktop and phone join the same room, which is how handoff keeps your stream running.")
                    card(title: "Handoff service",
                         value: auth.config.handoffAPIURL.isEmpty ? "Not configured" : auth.config.handoffAPIURL,
                         footnote: auth.config.handoffAPIURL.isEmpty
                            ? "Add the GAKI_HANDOFF_API_URL secret and rebuild to connect."
                            : "Connected build target for /join and /start-broadcast.")
                    card(title: "Signed in as", value: auth.session?.email ?? "", footnote: nil)
                    Text("Scene import and live handoff controls arrive with the broadcast engine in the next update.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, GakiSpacing.l)
                .padding(.top, GakiSpacing.l)
                .padding(.bottom, 130)
            }
        } else {
            EmptyStateView(
                systemImage: "square.grid.2x2",
                title: "Sign in to open your studio",
                message: "Scenes, handoff and stream health live here.",
                actionTitle: "Sign in",
                action: { _ = auth.requireSignIn() }
            )
        }
    }

    private func card(title: String, value: String, footnote: String?) -> some View {
        VStack(alignment: .leading, spacing: GakiSpacing.xs) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            Text(value).font(.body.monospaced()).textSelection(.enabled).lineLimit(2)
            if let footnote {
                Text(footnote).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(GakiSpacing.l)
        .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))
        .accessibilityElement(children: .combine)
    }
}
