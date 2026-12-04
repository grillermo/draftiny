import UIKit

/// The one screen: a full-height plain text view with three small buttons.
///
/// Everything here serves "open the app and you're already typing at the end":
/// the draft is read synchronously in `loadView`, the text view follows the
/// keyboard through `keyboardLayoutGuide` (no notification juggling), and
/// `focusAtEnd()` puts the caret after the last character and scrolls it into
/// view as the keyboard comes up.
final class EditorViewController: UIViewController, UITextViewDelegate {
    private let store: DraftStore
    /// Serial queue for every file write, so saves and History edits stay in order.
    private let writer = DispatchQueue(label: "draftiny.writer", qos: .utility)
    private var pendingSave: Task<Void, Never>?
    private var isDirty = false
    private var lastTextHeight: CGFloat = 0
    private var didSyncMirror = false

    // TextKit 1: the jump to the end is exact. TextKit 2 estimates the height of
    // text it hasn't laid out yet, so on long drafts the first scroll lands short.
    private let textView = UITextView(usingTextLayoutManager: false)
    private let shareButton = UIButton(type: .system)

    init(store: DraftStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: View

    override func loadView() {
        let root = UIView()
        root.backgroundColor = .systemBackground

        textView.text = store.loadDraft()
        textView.delegate = self
        textView.backgroundColor = .systemBackground
        textView.font = .preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 12, bottom: 16, right: 12)
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.translatesAutoresizingMaskIntoConstraints = false

        let bar = makeBar()
        root.addSubview(bar)
        root.addSubview(textView)

        let guide = root.keyboardLayoutGuide
        guide.followsUndockedKeyboard = true
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor),
            bar.leadingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.leadingAnchor, constant: 8),
            bar.trailingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.trailingAnchor, constant: -8),
            bar.heightAnchor.constraint(equalToConstant: 40),

            textView.topAnchor.constraint(equalTo: bar.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: guide.topAnchor),
        ])
        view = root
    }

    private func makeBar() -> UIStackView {
        let newPage = barButton("square.and.pencil", label: "New page", action: #selector(newPage))
        let history = barButton("clock.arrow.circlepath", label: "History", action: #selector(showHistory))
        configure(shareButton, symbol: "square.and.arrow.up", label: "Share", action: #selector(share))

        let spacer = UIView()
        let bar = UIStackView(arrangedSubviews: [newPage, spacer, history, shareButton])
        bar.axis = .horizontal
        bar.spacing = 4
        bar.translatesAutoresizingMaskIntoConstraints = false
        return bar
    }

    private func barButton(_ symbol: String, label: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        configure(button, symbol: symbol, label: label, action: action)
        return button
    }

    private func configure(_ button: UIButton, symbol: String, label: String, action: Selector) {
        let config = UIImage.SymbolConfiguration(textStyle: .body, scale: .medium)
        button.setImage(UIImage(systemName: symbol, withConfiguration: config), for: .normal)
        button.tintColor = .secondaryLabel
        button.accessibilityLabel = label
        button.addTarget(self, action: action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didSyncMirror else { return }
        didSyncMirror = true
        let store = store
        writer.async { store.syncMirror() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The keyboard arriving (or rotating) shrinks the text view; keep the
        // caret on screen instead of leaving it hidden under the keyboard.
        let height = textView.bounds.height
        if height != lastTextHeight {
            lastTextHeight = height
            if textView.isFirstResponder { scrollCaretIntoView() }
        }
    }

    // MARK: Focus

    /// Keyboard up, caret after the last character, end of the text in view.
    func focusAtEnd() {
        guard presentedViewController == nil else { return }
        loadViewIfNeeded()
        let end = (textView.text as NSString).length
        textView.selectedRange = NSRange(location: end, length: 0)
        if !textView.isFirstResponder { textView.becomeFirstResponder() }
        scrollCaretIntoView()
    }

    private func scrollCaretIntoView() {
        textView.layoutIfNeeded()
        // UITextView lays text out non-contiguously, so the caret rect at the end
        // of a long draft is an estimate until the text before it is laid out.
        // Finish the layout first; for a draft-sized text it takes milliseconds.
        textView.layoutManager.ensureLayout(for: textView.textContainer)
        guard let range = textView.selectedTextRange else { return }
        var caret = textView.caretRect(for: range.end)
        guard caret.origin.y.isFinite else { return }
        caret.size.height += textView.textContainerInset.bottom
        textView.scrollRectToVisible(caret, animated: false)
    }

    // MARK: Saving

    func textViewDidChange(_ textView: UITextView) {
        isDirty = true
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func save() {
        guard isDirty else { return }
        isDirty = false
        let text = textView.text ?? ""
        let store = store
        writer.async { store.saveDraft(text) }
    }

    /// Writes any pending edit now and waits for it. Called when the app leaves
    /// the foreground, where a debounced save could otherwise be lost.
    func flushSave() {
        pendingSave?.cancel()
        pendingSave = nil
        save()
        writer.sync {}
    }

    private func replaceText(with text: String) {
        textView.text = text
        isDirty = true
        save()
    }

    // MARK: Actions

    /// Moves the current text to History and starts a blank page.
    @objc private func newPage() {
        let text = textView.text ?? ""
        guard !text.isEmpty else { return }
        let store = store
        writer.async { store.archive(text) }
        replaceText(with: "")
        focusAtEnd()
    }

    @objc private func showHistory() {
        flushSave()
        let store = store
        let entries = writer.sync { store.loadHistory() }
        let list = HistoryViewController(entries: entries)
        list.onRestore = { [weak self] entry in self?.restore(entry) }
        list.onDelete = { [weak self] entry in
            guard let self else { return }
            let store = self.store
            self.writer.async { store.removeHistoryEntry(id: entry.id) }
        }
        let nav = UINavigationController(rootViewController: list)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        textView.resignFirstResponder()
        present(nav, animated: true)
    }

    /// The restored entry becomes the current page; what was there goes to History.
    private func restore(_ entry: HistoryEntry) {
        let current = textView.text ?? ""
        let store = store
        writer.async {
            store.removeHistoryEntry(id: entry.id)
            store.archive(current)
        }
        replaceText(with: entry.text)
        dismiss(animated: true) { [weak self] in self?.focusAtEnd() }
    }

    @objc private func share() {
        let text = textView.text ?? ""
        guard !text.isEmpty else { return }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceItem = shareButton
        present(sheet, animated: true)
    }
}
