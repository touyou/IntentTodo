// Chip showing favourite and due-date status.

import SwiftUI

public struct StatusBadge: View {
    /// `LocalizedStringResource`, not `String`: the latter makes the caller's literal
    /// verbatim and it never reaches the String Catalog.
    private let title: LocalizedStringResource
    private let systemImage: String
    private let color: Color

    public init(
        title: LocalizedStringResource,
        systemImage: String,
        color: Color
    ) {
        self.title = title
        self.systemImage = systemImage
        self.color = color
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
        .labelStyle(.tight)
        .font(.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
    }
}
