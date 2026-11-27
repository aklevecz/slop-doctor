import SwiftUI
import UIKit

/// The original against a result, split by a draggable divider
/// (src/lib/components/BeforeAfter.svelte). With no result yet, just the original.
struct BeforeAfterView: View {
    let beforeURL: URL?
    let afterURL: URL?
    let afterLabel: String
    let title: String

    /// The share of the width showing the "before" photo.
    @State private var split: CGFloat = 0.5
    @State private var loadedBefore: Loaded?
    @State private var loadedAfter: Loaded?

    /// An image with the URL it came from, so a late load for an old URL is never shown.
    private struct Loaded {
        let url: URL
        let image: UIImage
    }

    private var before: UIImage? {
        loadedBefore.flatMap { $0.url == beforeURL ? $0.image : nil }
    }

    private var after: UIImage? {
        loadedAfter.flatMap { $0.url == afterURL ? $0.image : nil }
    }

    var body: some View {
        if let beforeURL, let afterURL {
            comparison
                .task(id: [beforeURL, afterURL]) {
                    // Drop images for other URLs; the pipeline's task isn't cancelled with ours.
                    if loadedBefore?.url != beforeURL { loadedBefore = nil }
                    if loadedAfter?.url != afterURL { loadedAfter = nil }
                    let newBefore = try? await ImagePipeline.shared.image(for: beforeURL)
                    let newAfter = try? await ImagePipeline.shared.image(for: afterURL)
                    guard !Task.isCancelled else { return }
                    if let newBefore { loadedBefore = Loaded(url: beforeURL, image: newBefore) }
                    if let newAfter { loadedAfter = Loaded(url: afterURL, image: newAfter) }
                }
        } else if let beforeURL {
            RemoteImage(url: beforeURL, contentMode: .fit)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .inkBorder()
                .accessibilityElement()
                .accessibilityLabel("The slop as spotted: \(title)")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("photo.single")
        } else {
            Text("No photo on file")
                .capsLabel()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
                .inkBorder()
        }
    }

    /// The frame takes the result photo's proportions, as the web's does.
    private var ratio: CGFloat {
        guard let after, after.size.height > 0 else { return 4.0 / 3.0 }
        return after.size.width / after.size.height
    }

    private var comparison: some View {
        Theme.blank
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let height = geometry.size.height
                    let x = width * split
                    ZStack(alignment: .topLeading) {
                        photo(after)
                            .frame(width: width, height: height)
                            .clipped()
                        photo(before)
                            .frame(width: width, height: height)
                            .clipped()
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: x)
                            }
                        Theme.ink
                            .frame(width: 2, height: height)
                            .overlay(Rectangle().stroke(Theme.background, lineWidth: 1))
                            .offset(x: x - 1)
                        Text(verbatim: "↔")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.background)
                            .frame(width: 32, height: 32)
                            .background(Theme.ink)
                            .overlay(Rectangle().strokeBorder(Theme.background, lineWidth: 2))
                            .offset(x: x - 16, y: height / 2 - 16)
                        HStack(spacing: 0) {
                            tag("Before")
                            Spacer(minLength: 0)
                            tag(afterLabel)
                        }
                        .frame(width: width)
                    }
                    .frame(width: width, height: height, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                // Horizontal drags move the divider; vertical ones scroll the page.
                                guard abs(value.translation.width) >= abs(value.translation.height), width > 0 else { return }
                                split = min(max(value.location.x / width, 0), 1)
                            }
                    )
                }
            }
            .clipped()
            .inkBorder()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Before and \(afterLabel.lowercased()) comparison: \(title)")
            .accessibilityValue("\(Int((split * 100).rounded())) percent before")
            .accessibilityHint("Swipe up or down to move the divider")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: split = min(1, split + 0.1)
                case .decrement: split = max(0, split - 0.1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("comparison")
    }

    @ViewBuilder
    private func photo(_ image: UIImage?) -> some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Theme.blank
        }
    }

    private func tag(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold))
            .textCase(.uppercase)
            .foregroundStyle(Theme.background)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Theme.ink)
            .accessibilityHidden(true)
    }
}
