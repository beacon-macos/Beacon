import Foundation
import Observation

@MainActor
@Observable
final class ClipboardImagePreviewer {
    private(set) var preview: ClipboardImagePreview?

    @ObservationIgnored var onUnreadableImage: (() -> Void)?

    private let clipboardHistory: ClipboardHistory
    @ObservationIgnored private var loadingTask: Task<Void, Never>?

    init(clipboardHistory: ClipboardHistory) {
        self.clipboardHistory = clipboardHistory
    }

    func open(_ entry: ClipboardHistory.Entry) {
        preview = ClipboardImagePreview(entry: entry)
        loadingTask = Task {
            let image = await clipboardHistory.preview(of: entry, fitting: ClipboardImagePreview.size)
            guard !Task.isCancelled else { return }
            if let image {
                preview?.image = image
            } else {
                onUnreadableImage?()
            }
        }
    }

    func close() {
        loadingTask?.cancel()
        loadingTask = nil
        guard preview != nil else { return }
        preview = nil
    }
}
