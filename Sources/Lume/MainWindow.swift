import SwiftUI
import Terminal
import TerminalUI

struct MainWindow: View {
    @State private var session: TerminalSession?

    var body: some View {
        GeometryReader { geometry in
            TerminalView(session: $session)
                .onAppear {
                    startSession(width: geometry.size.width, height: geometry.size.height)
                }
                .onChange(of: geometry.size) { _, newSize in
                    resizeSession(width: newSize.width, height: newSize.height)
                }
        }
        .frame(minWidth: 600, minHeight: 400)
        .background(Color(nsColor: NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)))
        .navigationTitle(session?.state.windowTitle ?? "Lume")
    }

    private func startSession(width: CGFloat, height: CGFloat) {
        let cols = max(Int(width / 8), 80)
        let rows = max(Int(height / 17), 24)
        let session = TerminalSession(columns: cols, rows: rows)
        self.session = session
        do {
            try session.start()
        } catch {
            print("Failed to start terminal session: \(error)")
        }
    }

    private func resizeSession(width: CGFloat, height: CGFloat) {
        let cols = max(Int(width / 8), 1)
        let rows = max(Int(height / 17), 1)
        session?.resize(columns: cols, rows: rows)
    }
}
