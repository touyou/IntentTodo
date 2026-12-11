// Shared arrangement and chrome for the banners pinned above the todo list.

import SwiftUI

/// Message on the leading side, actions trailing. At accessibility sizes the actions drop
/// below the message: side by side, the text is squeezed to a few letters per line and the
/// banner can cover half the screen.
struct BannerLayout<Message: View, Actions: View>: View {
    private let message: Message
    private let actions: Actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(@ViewBuilder message: () -> Message, @ViewBuilder actions: () -> Actions) {
        self.message = message()
        self.actions = actions()
    }

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            message
                // The inset above the list proposes less height than the text needs, which
                // would cut the message to a few lines; `BannerStack` handles the overflow.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: isStacked ? 20 : 8) {
                actions
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        // Chrome is left to the system material rather than painted here.
        .background(.bar)
        .accessibilityElement(children: .combine)
    }
}
