import Foundation

/// Line-delimited JSON parser for .jsonl files.
enum JSONLReader {
    /// Decode each line of a JSONL file into the given type, skipping malformed lines.
    static func read<T: Decodable>(_ type: T.Type, from url: URL) -> [T] {
        guard let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .utf8) else {
            return []
        }
        return parse(type, from: content)
    }

    /// Decode each line of a JSONL string into the given type, skipping malformed lines.
    static func parse<T: Decodable>(_ type: T.Type, from content: String) -> [T] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return content
            .components(separatedBy: .newlines)
            .compactMap { line -> T? in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty,
                      let data = trimmed.data(using: .utf8) else {
                    return nil
                }
                return try? decoder.decode(T.self, from: data)
            }
    }

    /// Read the last N lines of a JSONL file efficiently.
    static func readTail<T: Decodable>(_ type: T.Type, from url: URL, count: Int) -> [T] {
        guard let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .utf8) else {
            return []
        }

        let lines = content.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let tail = Array(lines.suffix(count))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return tail.compactMap { line in
            guard let data = line.data(using: .utf8) else { return nil }
            return try? decoder.decode(T.self, from: data)
        }
    }
}
