import Foundation

public struct Journal: Codable, Equatable {
    private struct Session: Codable, Equatable {
        let world: WorldID
        let deadline: Date
    }

    public var selected: WorldID = .island
    private var progress: [String: ProgressState] = [:]
    private var session: Session?

    public init() {}

    public subscript(_ world: WorldID) -> ProgressState {
        get { progress[world.rawValue] ?? ProgressState() }
        set { progress[world.rawValue] = newValue }
    }

    public var deadline: Date? { session?.deadline }
    public var focusWorld: WorldID? { session?.world }

    public mutating func start(minutes: Int, now: Date) {
        guard minutes > 0 else { return }
        session = Session(world: selected, deadline: now.addingTimeInterval(Double(minutes) * 60))
    }

    public mutating func cancel() {
        session = nil
    }

    @discardableResult
    public mutating func finishIfDue(now: Date) -> WorldID? {
        guard let session, now >= session.deadline else { return nil }
        self.session = nil
        if self[session.world].focus < Int.max { self[session.world].focus += 1 }
        return session.world
    }

    public static func load(from url: URL) throws -> Journal {
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(Journal.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return Journal()
        }
    }

    public func save(to url: URL) throws {
        let data = try JSONEncoder().encode(self)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }
}
