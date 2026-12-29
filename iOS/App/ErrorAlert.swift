import SwiftUI

extension View {
    /// Shows the player's errors over this view. `isActive` is for when another
    /// view on top of it shows them instead.
    func errorAlert(for player: QueuePlayer, isActive: Bool = true) -> some View {
        modifier(ErrorAlertModifier(player: player, isActive: isActive))
    }
}

private struct ErrorAlertModifier: ViewModifier {
    let player: QueuePlayer
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert(
            player.error?.title ?? "",
            isPresented: Binding(
                get: { isActive && player.error != nil },
                set: { if !$0, isActive { player.error = nil } }
            ),
            presenting: player.error
        ) { _ in
            Button("OK") {}
        } message: { error in
            Text(error.failureReason ?? "")
        }
    }
}
