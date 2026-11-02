import UIKit

/// Past pages, newest first. Tap one to make it the current page again; swipe
/// to delete. Only built when opened, so it costs launch nothing.
final class HistoryViewController: UITableViewController {
    var onRestore: ((HistoryEntry) -> Void)?
    var onDelete: ((HistoryEntry) -> Void)?

    private var entries: [HistoryEntry]
    private let dateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    init(entries: [HistoryEntry]) {
        self.entries = entries
        super.init(style: .insetGrouped)
        title = "History"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .done,
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) }
        )
        updateEmptyState()
    }

    private func updateEmptyState() {
        guard entries.isEmpty else {
            tableView.backgroundView = nil
            return
        }
        var content = UIListContentConfiguration.cell()
        content.text = "Nothing here yet"
        content.secondaryText = "Pages you clear with New page appear here."
        content.textProperties.alignment = .center
        content.secondaryTextProperties.alignment = .center
        content.secondaryTextProperties.color = .secondaryLabel
        let empty = UIListContentView(configuration: content)
        let container = UIView()
        container.addSubview(empty)
        empty.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            empty.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            empty.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 24),
            empty.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -24),
        ])
        tableView.backgroundView = container
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        entries.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "entry")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "entry")
        let entry = entries[indexPath.row]
        var content = UIListContentConfiguration.subtitleCell()
        content.text = HistoryPreview.title(for: entry.text)
        content.textProperties.numberOfLines = 2
        content.secondaryText = "\(dateFormatter.localizedString(for: entry.date, relativeTo: Date())) · \(entry.text.count) characters"
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        onRestore?(entries[indexPath.row])
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete else { return }
        let entry = entries.remove(at: indexPath.row)
        tableView.deleteRows(at: [indexPath], with: .automatic)
        onDelete?(entry)
        updateEmptyState()
    }
}

/// The one-line label a History row shows for a page.
nonisolated enum HistoryPreview {
    static func title(for text: String) -> String {
        let collapsed = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(collapsed.prefix(160))
    }
}
