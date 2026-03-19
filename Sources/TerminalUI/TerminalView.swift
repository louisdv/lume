import SwiftUI
import AppKit
import Terminal

public struct TerminalView: NSViewRepresentable {
    public typealias NSViewType = TerminalNSView

    @Binding var session: TerminalSession?

    public init(session: Binding<TerminalSession?>) {
        self._session = session
    }

    public func makeNSView(context: Context) -> TerminalNSView {
        let nsView = TerminalNSView()
        nsView.session = session
        session?.delegate = context.coordinator
        context.coordinator.nsView = nsView
        return nsView
    }

    public func updateNSView(_ nsView: TerminalNSView, context: Context) {
        nsView.session = session
        session?.delegate = context.coordinator
        context.coordinator.nsView = nsView
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public class Coordinator: NSObject, TerminalSessionDelegate {
        weak var nsView: TerminalNSView?

        public func terminalSessionDidUpdateState(_ session: TerminalSession) {
            DispatchQueue.main.async { [weak self] in
                self?.nsView?.refresh()
            }
        }

        public func terminalSessionDidClose(_ session: TerminalSession) {}

        public func terminalSessionDidUpdateTitle(_ session: TerminalSession, title: String) {}
    }
}
