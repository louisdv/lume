import AppKit

public protocol SearchBarDelegate: AnyObject {
    func searchBar(_ searchBar: SearchBar, didUpdateQuery query: String, isRegex: Bool)
    func searchBarDidRequestNextMatch(_ searchBar: SearchBar)
    func searchBarDidRequestPreviousMatch(_ searchBar: SearchBar)
    func searchBarDidRequestClose(_ searchBar: SearchBar)
}

public final class SearchBar: NSView, NSTextFieldDelegate {
    public weak var searchDelegate: SearchBarDelegate?

    private let searchField: NSTextField
    private let regexButton: NSButton
    private let countLabel: NSTextField
    private let prevButton: NSButton
    private let nextButton: NSButton

    public static let barHeight: CGFloat = 32

    private var isRegex: Bool = false
    private var debounceTimer: Timer?

    override public var isFlipped: Bool { true }

    public init() {
        searchField = NSTextField()
        regexButton = NSButton(title: ".*", target: nil, action: nil)
        countLabel = NSTextField(labelWithString: "0/0")
        prevButton = NSButton(title: "\u{25B2}", target: nil, action: nil)
        nextButton = NSButton(title: "\u{25BC}", target: nil, action: nil)

        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor(srgbRed: 0.15, green: 0.15, blue: 0.15, alpha: 0.95).cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor(srgbRed: 0.3, green: 0.3, blue: 0.3, alpha: 1).cgColor

        searchField.placeholderString = "Search\u{2026}"
        searchField.font = NSFont.systemFont(ofSize: 12)
        searchField.isBezeled = true
        searchField.bezelStyle = .roundedBezel
        searchField.delegate = self
        addSubview(searchField)

        regexButton.setButtonType(.toggle)
        regexButton.bezelStyle = .recessed
        regexButton.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        regexButton.target = self
        regexButton.action = #selector(toggleRegex)
        addSubview(regexButton)

        countLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countLabel.textColor = NSColor.secondaryLabelColor
        countLabel.alignment = .center
        addSubview(countLabel)

        prevButton.bezelStyle = .recessed
        prevButton.font = NSFont.systemFont(ofSize: 10)
        prevButton.target = self
        prevButton.action = #selector(previousMatch)
        addSubview(prevButton)

        nextButton.bezelStyle = .recessed
        nextButton.font = NSFont.systemFont(ofSize: 10)
        nextButton.target = self
        nextButton.action = #selector(nextMatch)
        addSubview(nextButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override public func layout() {
        super.layout()
        let h = bounds.height
        let pad: CGFloat = 4
        var x: CGFloat = pad

        let fieldWidth = bounds.width - 190
        searchField.frame = CGRect(x: x, y: pad, width: fieldWidth, height: h - 2 * pad)
        x += fieldWidth + pad

        regexButton.frame = CGRect(x: x, y: pad, width: 28, height: h - 2 * pad)
        x += 32

        countLabel.frame = CGRect(x: x, y: pad, width: 50, height: h - 2 * pad)
        x += 54

        prevButton.frame = CGRect(x: x, y: pad, width: 24, height: h - 2 * pad)
        x += 26
        nextButton.frame = CGRect(x: x, y: pad, width: 24, height: h - 2 * pad)
    }

    public func activate() {
        window?.makeFirstResponder(searchField)
    }

    public func updateCount(current: Int, total: Int) {
        if total == 0 {
            countLabel.stringValue = "0/0"
        } else {
            countLabel.stringValue = "\(current)/\(total)"
        }
    }

    public func setInvalidRegex(_ invalid: Bool) {
        searchField.textColor = invalid ? .systemRed : .labelColor
    }

    @objc private func toggleRegex() {
        isRegex = regexButton.state == .on
        fireSearch()
    }

    @objc private func nextMatch() {
        searchDelegate?.searchBarDidRequestNextMatch(self)
    }

    @objc private func previousMatch() {
        searchDelegate?.searchBarDidRequestPreviousMatch(self)
    }

    public func controlTextDidChange(_ obj: Notification) {
        debounceTimer?.invalidate()
        debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
            self?.fireSearch()
        }
    }

    public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                searchDelegate?.searchBarDidRequestPreviousMatch(self)
            } else {
                searchDelegate?.searchBarDidRequestNextMatch(self)
            }
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            searchDelegate?.searchBarDidRequestClose(self)
            return true
        }
        return false
    }

    private func fireSearch() {
        let query = searchField.stringValue
        searchDelegate?.searchBar(self, didUpdateQuery: query, isRegex: isRegex)
    }
}
