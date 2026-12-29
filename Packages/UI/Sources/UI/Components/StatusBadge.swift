// Chip showing favourite and due-date status. One type for every platform, with a size
// variant for the visual differences.

import SwiftUI

public struct StatusBadge: View {
    /// Absorbs the difference in visual weight between platforms.
    public enum Size: Sendable {
        /// Used in the detail header on iOS, iPadOS and macOS.
        case compact
        /// Larger, for legibility in visionOS's spatial UI.
        case prominent
    }

    /// `LocalizedStringResource`, not `String`: the latter makes the caller's literal
    /// verbatim and it never reaches the String Catalog.
    private let title: LocalizedStringResource
    private let systemImage: String
    private let color: Color
    private let size: Size

    public init(
        title: LocalizedStringResource,
        systemImage: String,
        color: Color,
        size: Size = .compact
    ) {
        self.title = title
        self.systemImage = systemImage
        self.color = color
        self.size = size
    }

    public var body: some View {
        Label {
            // Not tinted: system colors on a pale capsule of the same color miss 4.5:1 in light.
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
        }
        // See `TightLabelStyle`: the default gap comes apart inside a capsule.
        .labelStyle(size == .compact ? .tight : .tightProminent)
        .font(size == .compact ? .caption : .subheadline)
        .padding(.horizontal, size == .compact ? 8 : 12)
        .padding(.vertical, size == .compact ? 4 : 6)
        .background(color.opacity(0.15), in: Capsule())
    }
}
