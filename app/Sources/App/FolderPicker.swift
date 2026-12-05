import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The system's picker, asked for a folder: the game folder in the Files app, on the device or
/// in iCloud Drive.
///
/// It is the picker of UIKit, shown in a sheet as the dictionary import's is: the picker of
/// SwiftUI's `fileImporter`, which stood here before, was reported from a real iPhone as not
/// reacting. The app is lent the folder where it lies, and takes the loan up in the picker's
/// answer, at once: whoever gets the folder gives it back with
/// `stopAccessingSecurityScopedResource` when `lent` is true.
struct FolderPicker: UIViewControllerRepresentable {
    /// The chosen folder and whether it was lent, or nothing when the picker was closed.
    let picked: (URL?, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(picked: picked) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let picked: (URL?, Bool) -> Void

        init(picked: @escaping (URL?, Bool) -> Void) { self.picked = picked }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                picked(nil, false)
                return
            }
            picked(url, url.startAccessingSecurityScopedResource())
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            picked(nil, false)
        }
    }
}
