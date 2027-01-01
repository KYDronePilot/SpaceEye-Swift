//
//  DeleteConfirmation.swift
//  SpaceEye
//
//  Asking whether to delete a custom view, from its editor and from the
//  gallery.
//

import SwiftUI

private struct DeleteConfirmation: ViewModifier {
    let view: CustomView?
    @Binding var isPresented: Bool
    let willDelete: () -> Void

    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Delete “\(view?.name ?? "")”?", isPresented: $isPresented, titleVisibility: .visible, presenting: view
        ) { view in
            Button("Delete View", role: .destructive) {
                willDelete()
                withAnimation { model.deleteCustomView(view) }
            }
        } message: { view in
            Text(model.selectedViewID == view.id
                ? "Your widgets will go back to the full disk view from the same satellite."
                : "Widgets that are set to it will show the view chosen in SpaceEye.")
        }
    }
}

extension View {
    /// Ask whether to delete a custom view, and delete it if so.
    ///
    /// - Parameter willDelete: Called just before it is deleted
    func confirmsDeletion(
        of view: CustomView?, isPresented: Binding<Bool>, willDelete: @escaping () -> Void = {}
    ) -> some View {
        modifier(DeleteConfirmation(view: view, isPresented: isPresented, willDelete: willDelete))
    }
}
