#if os(iOS) || os(visionOS) || os(macOS)
import SwiftUI

extension EnvironmentValues {
    /// Off in a macOS settings pane, where the tab already carries the section's name.
    @Entry var settingsSectionShowsHeader = true
}

extension View {
    /// A macOS Form draws Button and ShareLink with a bezel; this matches them to the Link rows.
    func settingsRowButtonStyle() -> some View {
        #if os(macOS)
        buttonStyle(.link)
        #else
        self
        #endif
    }
}

/// A settings row that opens another screen: pushed on iOS and visionOS, a sheet with its own
/// navigation stack on macOS, where the settings window has nothing to push onto.
struct SettingsSubscreenLink<Destination: View, RowLabel: View>: View {
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> RowLabel

    #if os(macOS)
    @State private var isPresented = false
    #endif

    var body: some View {
        #if os(macOS)
        Button {
            isPresented = true
        } label: {
            HStack {
                label()
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                destination()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                isPresented = false
                            }
                        }
                    }
            }
            .frame(minWidth: 480, minHeight: 520)
        }
        #else
        NavigationLink(destination: destination, label: label)
        #endif
    }
}
#endif
