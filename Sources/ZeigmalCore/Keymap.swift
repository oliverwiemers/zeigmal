import Foundation

/// A JSON file that names shortcuts for one or more apps. "*" stands for every app.
public struct Keymap: Codable, Sendable {
    public var apps: [String]
    public var shortcuts: [String: String]

    public init(apps: [String], shortcuts: [String: String]) {
        self.apps = apps
        self.shortcuts = shortcuts
    }
}

public struct KeymapIndex: Sendable {
    struct Match: Equatable {
        var name: String?
        /// More keys could still complete a longer chord.
        var isPrefix = false
    }

    private var names: [String: [[KeyStroke]: String]] = [:]
    private var prefixes: [String: Set<[KeyStroke]>] = [:]
    /// What could not be read, for the person editing the files.
    public private(set) var problems: [String] = []

    public init() {}

    /// Later files win, so load the user's own folder last.
    public init(folders: [URL]) {
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for file in files.sorted(by: { $0.path < $1.path }) where file.pathExtension == "json" {
                do {
                    add(try JSONDecoder().decode(Keymap.self, from: Data(contentsOf: file)), source: file.lastPathComponent)
                } catch {
                    problems.append("\(file.lastPathComponent) is not a valid keymap")
                }
            }
        }
    }

    public mutating func add(_ keymap: Keymap, source: String = "keymap") {
        for (keys, name) in keymap.shortcuts {
            guard let chord = KeyStroke.chord(keys) else {
                problems.append("\(source): cannot read “\(keys)”")
                continue
            }
            for app in keymap.apps {
                names[app, default: [:]][chord] = name
                for length in 1..<max(chord.count, 1) {
                    prefixes[app, default: []].insert(Array(chord.prefix(length)))
                }
            }
        }
    }

    func match(_ presses: [Press], app: String?) -> Match {
        var sequences: [[KeyStroke]] = [[]]
        for press in presses {
            sequences = sequences.flatMap { head in press.spellings.map { head + [$0] } }
        }
        var match = Match()
        for scope in [app, "*"].compactMap({ $0 }) {
            for sequence in sequences {
                if match.name == nil { match.name = names[scope]?[sequence] }
                if prefixes[scope]?.contains(sequence) == true { match.isPrefix = true }
            }
        }
        return match
    }
}
