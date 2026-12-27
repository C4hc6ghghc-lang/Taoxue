import Foundation
import SwiftUI

// A single snapshot per operation. Progress changes repaint this small overlay,
// not the desk, editor or PencilKit surfaces. No polling when the app is idle.
@MainActor final class FileActivity: ObservableObject, Identifiable {
    enum Mode { case bytes, pages, restore }
    let title: String
    let mode: Mode
    let progress = Progress(totalUnitCount: -1)
    @Published private(set) var cancelling = false
    @Published private(set) var finishing = false
    @Published private(set) var amount: (done: Int64, total: Int64)?

    init(_ title: String, mode: Mode) {
        self.title = title
        self.mode = mode
    }
    func cancel() {
        guard !finishing else { return }
        cancelling = true
        progress.cancel()
    }
    func seal() throws {
        if progress.isCancelled { throw CancellationError() }
        finishing = true
    }
    func reporter() -> @Sendable (Int64, Int64) throws -> Void {
        let signal = progress
        return { [weak self] done, total in
            try Task.checkCancellation()
            if signal.isCancelled { throw CancellationError() }
            // At most ~160 byte-count updates even for multi-GB books.
            guard total > 0, done >= 0, done <= total else { return }
            if done != total && signal.totalUnitCount == total
                && done - signal.completedUnitCount < max(1, total / 160)
            {
                return
            }
            signal.totalUnitCount = total
            signal.completedUnitCount = done
            Task { @MainActor in
                guard let self, !self.finishing, !self.cancelling, done >= (self.amount?.done ?? 0) else {
                    return
                }
                self.amount = (done, total)
            }
        }
    }
}

private struct FileActivityView: View {
    @ObservedObject var job: FileActivity
    @Environment(\.palette) private var palette

    private var caption: String {
        if job.cancelling { return "正在取消…" }
        if job.finishing { return "正在完成…" }
        guard let pair = job.amount else { return "正在准备文件…" }
        if job.mode == .pages { return "\(pair.done) / \(pair.total) 页" }
        return LocalFiles.human(pair.done) + " / " + LocalFiles.human(pair.total)
    }
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Text(job.title).font(.callout.weight(.semibold))
                if let pair = job.amount {
                    ProgressView(value: Double(pair.done), total: Double(pair.total)).tint(palette.accent)
                } else {
                    ProgressView().progressViewStyle(.linear)
                }
                Text(caption).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                if job.mode == .restore { Text("校验通过后才替换本机内容。").font(.footnote) }
            }.accessibilityElement(children: .combine)
            if !job.finishing {
                Button("取消") { job.cancel() }.disabled(job.cancelling).accessibilityLabel("取消" + job.title)
            }
        }.padding(18).frame(maxWidth: 380).surfaceFinish(radius: 24).padding(.horizontal, 18).padding(
            .bottom, 14)
    }
}

struct TransferLayer: ViewModifier {
    @ObservedObject var store: Store
    func body(content: Content) -> some View {
        let replacing = store.fileActivity?.mode == .restore
        content.disabled(replacing).accessibilityHidden(replacing).overlay(
            alignment: replacing ? .center : .bottom
        ) {
            if let job = store.fileActivity {
                if replacing { Color.black.opacity(0.16).ignoresSafeArea() }
                FileActivityView(job: job).id(job.id)
            }
        }
    }
}
