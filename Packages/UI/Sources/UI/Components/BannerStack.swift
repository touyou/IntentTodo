// Holder for the banners pinned above the todo list.

import SwiftUI

/// Shows the banners at their full height. Past `maxHeight` they scroll instead: at
/// accessibility sizes two banners can be taller than the screen, and squeezing them
/// truncates the message while still covering the list.
struct BannerStack<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        let banners = VStack(spacing: 0) {
            content
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            contentHeight = height
        }

        if contentHeight > maxHeight {
            ScrollView {
                banners
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: maxHeight)
        } else {
            banners
        }
    }
}
