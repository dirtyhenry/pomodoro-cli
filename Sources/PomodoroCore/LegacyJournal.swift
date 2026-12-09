import Foundation

/// The YAML-ish `journal.yml` the CLI has always appended to. Kept for scripts that read it,
/// and imported once into the structured store.
public enum LegacyJournal {
    public static let fileName = "journal.yml"

    /// The date format of the journal: short date, medium time, in the current locale.
    public static func makeDateFormatter(locale: Locale = .current, timeZone: TimeZone = .current) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        return formatter
    }

    /// One entry, exactly as the CLI wrote it before.
    public static func entry(for pomodoro: Pomodoro, formatter: DateFormatter = makeDateFormatter()) -> String {
        let message = pomodoro.task.isEmpty ? "n/a" : pomodoro.task
        return [
            "-",
            "  - startDate: \(formatter.string(from: pomodoro.startDate))",
            "  - endDate: \(formatter.string(from: pomodoro.endDate))",
            "  - message: \(message)"
        ].joined(separator: "\n").appending("\n")
    }

    /// Reads entries back. Entries whose dates don't parse are skipped.
    public static func parse(
        _ text: String,
        formatter: DateFormatter = makeDateFormatter(),
        makeID: () -> UUID = UUID.init
    ) -> [Pomodoro] {
        var result: [Pomodoro] = []
        var fields: [String: String] = [:]

        // Older versions wrote the date without the comma (`01/06/2023 16:14:22`).
        let withoutComma = DateFormatter()
        withoutComma.locale = formatter.locale
        withoutComma.timeZone = formatter.timeZone
        withoutComma.dateFormat = formatter.dateFormat.replacingOccurrences(of: ", ", with: " ")
        func date(_ text: String?) -> Date? {
            guard let text else { return nil }
            return formatter.date(from: text) ?? withoutComma.date(from: text)
        }

        func flush() {
            defer { fields = [:] }
            guard let start = date(fields["startDate"]), let end = date(fields["endDate"]) else { return }
            let message = fields["message"] ?? ""
            result.append(Pomodoro(
                id: makeID(),
                startDate: start,
                duration: max(0, end.timeIntervalSince(start)),
                task: message == "n/a" ? "" : message
            ))
        }

        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine
            if line == "-" {
                flush()
                continue
            }
            // Older versions started an entry on the same line as its first field: `- - startDate: …`.
            if line.hasPrefix("- - ") {
                flush()
                line = String(line.dropFirst(2))
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("- "), let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2) ..< colon])
            let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            fields[key] = value
        }
        flush()
        return result
    }
}
