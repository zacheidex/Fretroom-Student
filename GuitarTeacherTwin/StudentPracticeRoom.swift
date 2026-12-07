#if os(iOS)
import SwiftUI
import AVFoundation
import WebKit
import UIKit

struct StudentPracticeRoom: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(StudioAudio.self) private var studioAudio

    @State private var closing = false

    var body: some View {
        NavigationStack {
            StudentRoomWebView(closing: closing, onClose: { dismiss() })
                .navigationTitle("Student practice")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { closing = true }.disabled(closing) } }
        }
        .onAppear { studioAudio.stop() }
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }
}

private struct StudentRoomWebView: UIViewRepresentable {
    let closing: Bool
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(context.coordinator, name: "studentAudio")
        let view = WKWebView(frame: .zero, configuration: config)
        context.coordinator.view = view
        view.navigationDelegate = context.coordinator
        if let url = Bundle.main.url(forResource: "StudentRoom", withExtension: "html") {
            context.coordinator.resource = url.standardizedFileURL
            view.loadFileURL(url, allowingReadAccessTo: url)
        }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard closing, !context.coordinator.finishing else { return }
        context.coordinator.finishing = true
        view.callAsyncJavaScript("await window.roomFinish?.()", arguments: [:], in: nil, in: .page) { _ in onClose() }
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.stop()
        NotificationCenter.default.removeObserver(coordinator)
        view.configuration.userContentController.removeScriptMessageHandler(forName: "studentAudio")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        weak var view: WKWebView?
        var resource: URL?
        var finishing = false
        private var engine: AVAudioEngine?
        private var token: Int?
        private var active = false

        override init() {
            super.init()
            for name in [UIApplication.didEnterBackgroundNotification, AVAudioSession.interruptionNotification,
                         AVAudioSession.mediaServicesWereResetNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(interrupted), name: name, object: nil)
            }
        }
        @objc private func interrupted() {
            if let token { signalEnd(token) }
            stop()
        }
        private func signalEnd(_ id: Int) {
            view?.evaluateJavaScript("window.roomAppleAudio(\(id),null,0)", completionHandler: nil)
        }
        func stop() {
            token = nil
            if let engine {
                engine.stop()
                engine.inputNode.removeTap(onBus: 0)
                self.engine = nil
            }
            if active {
                active = false
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.targetFrame?.isMainFrame == true && action.request.url?.standardizedFileURL == resource ? .allow : .cancel)
        }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let resource,
                  message.frameInfo.request.url?.standardizedFileURL == resource,
                  let fields = message.body as? [String: Any] else { return }
            switch fields["action"] as? String {
            case "start":
                if let id = fields["token"] as? Int { start(id) }
            case "stop":
                if let id = fields["token"] as? Int, id == token { stop() }
            case "review":
                guard let id = fields["id"] as? Int, let address = fields["address"] as? String,
                      let teachers = fields["teachers"] as? String, let raw = fields["audio"] as? String,
                      raw.utf8.count <= (teachers.hasSuffix("-full") ? 78_000_000 : 11_000_000), let bytes = Data(base64Encoded: raw) else { return }
                let lesson = fields["lesson"] as? String
                Task { [weak self] in
                    var args: [String: Any] = ["id": id, "result": NSNull(), "error": NSNull()]
                    do { args["result"] = try await StudentRoomReview.request(address: address, teachers: teachers, audio: bytes, lesson: lesson) }
                    catch { args["error"] = error.localizedDescription }
                    self?.view?.callAsyncJavaScript("window.roomAppleReviewResult(id,result,error)", arguments: args, in: nil, in: .page, completionHandler: nil)
                }
            case "export":
                if let raw = fields["data"] as? String { export(raw) }
            default: break
            }
        }

        private func start(_ id: Int) {
            stop()
            token = id
            Task { [weak self] in
                let allowed = await AVAudioApplication.requestRecordPermission()
                guard let self, self.token == id else { return }
                guard allowed else { self.signalEnd(id); self.stop(); return }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
                    try session.setActive(true)
                    self.active = true
                    let engine = AVAudioEngine()
                    let input = engine.inputNode
                    let format = input.outputFormat(forBus: 0)
                    guard format.channelCount > 0, format.sampleRate.isFinite, format.sampleRate >= 8000 else {
                        self.signalEnd(id); self.stop(); return
                    }
                    Self.installTap(input, format: format) { [weak self] bytes, rate in
                        guard let self, self.token == id else { return }
                        self.view?.evaluateJavaScript("window.roomAppleAudio(\(id),'\(bytes)',\(rate))", completionHandler: nil)
                    }
                    self.engine = engine
                    engine.prepare()
                    try engine.start()
                } catch { self.signalEnd(id); self.stop() }
            }
        }
        nonisolated private static func installTap(_ input: AVAudioInputNode, format: AVAudioFormat,
            deliver: @escaping @MainActor @Sendable (String, Double) -> Void) {
            let rate = format.sampleRate
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
                let pcm = InputSamples.mono(buffer).map { Int16((max(-1, min(1, $0)) * 32767).rounded()).littleEndian }
                let encoded = pcm.withUnsafeBytes { Data($0).base64EncodedString() }
                Task { @MainActor in deliver(encoded, rate) }
            }
        }

        private func export(_ raw: String) {
            guard raw.utf8.count <= 80_000_000, let wav = Data(base64Encoded: raw),
                  wav.prefix(4) == Data("RIFF".utf8), let view, let root = view.window?.rootViewController else { return }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("Fretroom-\(UUID().uuidString).wav")
            do { try wav.write(to: file, options: .atomic) } catch { return }
            var parent = root
            while let next = parent.presentedViewController { parent = next }
            let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            share.popoverPresentationController?.sourceView = view
            share.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: file) }
            parent.present(share, animated: true)
        }
    }
}
#endif
