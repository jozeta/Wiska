import Core
import SwiftUI

struct HUDView: View {
    let model: HUDModel
    static let contentHeight: CGFloat = 44
    /// The preview row: the text sits at its top, with a little room left below it.
    static let previewHeight: CGFloat = 22
    /// How far the preview row tucks up under the waveform row (tightens the gap between them).
    static let previewOverlap: CGFloat = 11
    /// The badge-and-waveform row sits this much above its row's centre, closer to the notch.
    static let waveformLift: CGFloat = 2

    static func height(expanded: Bool) -> CGFloat {
        contentHeight + (expanded ? previewHeight - previewOverlap : 0)
    }

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 18,
                                           bottomTrailingRadius: 18, topTrailingRadius: 0)
        let height = Self.height(expanded: model.expanded)
        let visible = HUDReveal.visibleHeight(insetTop: model.insetTop, contentHeight: height,
                                              reveal: model.reveal)
        VStack(spacing: 0) {
            Color.clear.frame(height: model.insetTop)       // the notch itself
            content
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: height, alignment: .top)
                .opacity(model.reveal)
                .offset(y: HUDReveal.contentOffset(reveal: model.reveal))
        }
        .background(alignment: .top) { shape.fill(Color.black).frame(height: visible) }
        .mask(alignment: .top) { shape.frame(height: visible) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(AuroraTheme.textPrimary)
    }

    @ViewBuilder private var content: some View {
        switch model.content {
        case .hidden:
            EmptyView()
        case .listening(let audio, let badge, let preview, let handsFree, _, let micSilent):
            VStack(spacing: -Self.previewOverlap) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Text(HUDContent.badgeText(badge: badge, micSilent: micSilent))
                        if handsFree { Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)) }
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .foregroundStyle(AuroraTheme.start(model.highlight))
                    .background(AuroraTheme.start(model.highlight).opacity(0.13), in: RoundedRectangle(cornerRadius: 4))
                    WaveformView(audio: audio, highlight: model.highlight)   // takes the rest of the width
                }
                .padding(.horizontal, 4)
                .frame(height: Self.contentHeight)
                .offset(y: -Self.waveformLift)
                if model.expanded {
                    PreviewTicker(text: preview)
                        .frame(height: Self.previewHeight, alignment: .top)
                }
            }
        case .working(let text, _):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(AuroraTheme.start(model.highlight))
                Text(text)
            }
        case .message(let text):
            Text(text)
        case .error(let text):
            Text(text).foregroundStyle(AuroraTheme.danger)
        }
    }
}
