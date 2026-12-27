import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Hold the grant from the original delegate callback through the whole queue,
/// including folder enumeration. A copied URL in our sandbox needs no grant.
final class ScopedInput: @unchecked Sendable {
    let url: URL
    let granted: Bool
    let temporary: Bool
    init(_ url: URL, temporary: Bool = false) {
        self.url = url
        self.temporary = temporary
        granted = url.startAccessingSecurityScopedResource()
    }
    deinit {
        if granted { url.stopAccessingSecurityScopedResource() }
    }
}

@MainActor
func frontController() -> UIViewController? {
    guard
        let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
        var view = scene.keyWindow?.rootViewController
    else { return nil }
    while let child = view.presentedViewController {
        if child.isBeingDismissed { return nil }
        view = child
    }
    return view.viewIfLoaded?.window == nil ? nil : view
}

/// Each invocation owns an immutable choice of mode. Present the real UIKit
/// picker directly, not as a child controller in a second SwiftUI sheet.
@MainActor final class DocumentAccess: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate
{
    @MainActor enum Mode {
        case copy, open, directory
        func makePicker() -> UIDocumentPickerViewController {
            let types: [UTType] = self == .directory ? [.folder] : [.pdf, .image, .text, .data]
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: self == .copy)
            picker.allowsMultipleSelection = self != .directory
            picker.shouldShowFileExtensions = true
            picker.modalPresentationStyle = .fullScreen
            return picker
        }
    }
    private weak var current: UIDocumentPickerViewController?
    private var callback: (([URL]) -> Void)?
    private var starting = false
    func present(_ mode: Mode, intake: Intake, receive: @escaping ([URL]) -> Void) {
        guard !starting, current?.presentingViewController == nil else { return }
        starting = true
        Task {
            defer { starting = false }
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(90))
                guard let host = frontController(), !host.isBeingPresented,
                    host.transitionCoordinator == nil, !(host is UIAlertController)
                else { continue }
                let picker = mode.makePicker()
                current = picker
                callback = receive
                picker.delegate = self
                picker.presentationController?.delegate = self
                host.present(picker, animated: true)
                return
            }
            intake.errors = ["系统选取窗口未能打开。可以在「文件」长按书本并拷贝，回到这里点「粘贴导入」。"]
        }
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard current === controller else { return }
        // Secure the file URL while the picker still owns the selected item.
        callback?(urls)
        finish(controller)
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(controller) }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if let picker = presentationController.presentedViewController as? UIDocumentPickerViewController {
            finish(picker)
        }
    }
    private func finish(_ picker: UIDocumentPickerViewController) {
        guard current === picker else { return }
        current = nil
        callback = nil
        if !picker.isBeingDismissed && picker.presentingViewController != nil {
            picker.dismiss(animated: true)
        }
    }
}

// Prefer the actual file over an ephemeral public.file-url or a thumbnail.
// The provider is allowed to delete its representation as the completion returns.
enum ProviderFile {
    static func read(_ provider: NSItemProvider, completion: @escaping (Result<ScopedInput, Error>) -> Void) {
        let ids = provider.registeredTypeIdentifiers
        let link = UTType.fileURL.identifier
        let hasLink = provider.hasItemConformingToTypeIdentifier(link)
        let types = ids.filter {
            guard let type = UTType($0) else { return false }
            return $0 != link && type.conforms(to: .data) && !type.conforms(to: .url)
                && !type.conforms(to: .directory)
        }
        let preferred =
            types.first(where: { UTType($0)?.conforms(to: .pdf) == true })
            ?? types.first(where: { $0 != UTType.data.identifier && UTType($0)?.preferredFilenameExtension != nil }
            )
            ?? types.first
        let suggestion = provider.suggestedName
        func loadURL(_ error: Error?) {
            guard hasLink else {
                completion(.failure(error ?? Failure.format))
                return
            }
            provider.loadItem(forTypeIdentifier: link, options: nil) { value, issue in
                let file =
                    (value as? URL)
                    ?? (value as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    ?? (value as? String).flatMap { URL(string: $0) }
                guard let file, file.isFileURL else {
                    completion(.failure(issue ?? error ?? Failure.format))
                    return
                }
                completion(.success(ScopedInput(file)))
            }
        }
        guard let type = preferred else {
            loadURL(nil)
            return
        }
        provider.loadFileRepresentation(forTypeIdentifier: type) { original, issue in
            guard let original else {
                loadURL(issue)
                return
            }
            do {
                let input = ScopedInput(original)
                let temp = try withExtendedLifetime(input) {
                    var name = ((suggestion ?? original.lastPathComponent) as NSString).lastPathComponent
                    if name.isEmpty || name == "." || name == ".." { name = "资料" }
                    if (name as NSString).pathExtension.isEmpty {
                        let ext =
                            original.pathExtension.isEmpty
                            ? UTType(type)?.preferredFilenameExtension : original.pathExtension
                        if let ext { name += "." + ext }
                    }
                    let file = try Disk.temp(name)
                    try FileManager.default.copyItem(at: original, to: file)
                    return file
                }
                completion(.success(ScopedInput(temp, temporary: true)))
            } catch { loadURL(error) }
        }
    }
}

/// A return from Files can land on top of an open notebook or reader.
/// The receipt belongs to the active presentation, without closing that work.
struct IncomingReceipt: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var intake: Intake
    @State private var open: Material?
    @State private var opening: Book?
    let close: (Book?) -> Void
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 17) {
                    if intake.working {
                        ProgressView(value: intake.fraction).frame(maxWidth: 370)
                        Text(intake.activity).font(.headline)
                    } else if let item = store.file(intake.last) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 43)).foregroundStyle(.green)
                        Text(item.name).font(.headline).lineLimit(3)
                        Text("已保存到本机资料库").foregroundStyle(.secondary)
                        if let warning = item.warning { Text(warning).font(.footnote) }
                        Button("打开资料", systemImage: "book") { open = item }.buttonStyle(TaoButton(selected: true))
                    }
                    if !intake.errors.isEmpty {
                        Text(intake.errors.prefix(3).joined(separator: "\n")).foregroundStyle(.red)
                        Text("可在「文件」中长按书本，点「拷贝」，然后在涛学资料库点「粘贴导入」。").font(.callout)
                    }
                }.multilineTextAlignment(.center).padding(28)
            }.navigationTitle("接收资料").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { close(nil) } }
                .sheet(item: $open, onDismiss: { if let opening { close(opening) } }) { file in
                    Reader(file: file, insert: nil, startWriting: { book in
                        opening = book
                        open = nil
                    })
                }
        }
    }
}

// File providers may vend a materialized URL different from the one the user
// selected. Hold the coordination for the entire read, including validation.
enum ProviderAccess {
    static func read<T>(_ url: URL, cancelling progress: Progress? = nil, _ action: (URL) throws -> T) throws -> T {
        if progress?.isCancelled == true { throw CancellationError() }
        let home = NSHomeDirectory()
        if url.path.hasPrefix(home + "/") || url.path.hasPrefix("/private" + home + "/") {
            return try action(url)
        }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        progress?.cancellationHandler = { coordinator.cancel() }
        // Limit only the wait for a provider, not the duration of the copy.
        let timeout = DispatchWorkItem { coordinator.cancel() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 45, execute: timeout)
        defer {
            timeout.cancel()
            progress?.cancellationHandler = nil
        }
        var issue: NSError?
        var result: Result<T, Error>?
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &issue) { local in
            timeout.cancel()
            result = Result { try action(local) }
        }
        if let result { return try result.get() }
        if progress?.isCancelled == true { throw CancellationError() }
        if let issue {
            if FileManager.default.isReadableFile(atPath: url.path) { return try action(url) }
            throw issue
        }
        throw Failure.format
    }
}
