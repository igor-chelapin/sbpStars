import SwiftUI
import UniformTypeIdentifiers

/// Hands over a copy of the file: with sideloaded signatures the usual importer often ignores the tap.
struct FilePicker: UIViewControllerRepresentable {
    let done: (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let done: (URL) -> Void
        init(done: @escaping (URL) -> Void) { self.done = done }
        func documentPicker(_ picker: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { done(url) }
        }
    }
}
