import Foundation
import FirebaseDatabase
import os

protocol RepositoryListener: AnyObject {
    func cancel()
}

/// Persistence boundary for projects and rooms. ViewModels and views never touch Firebase directly.
protocol ProjectRepositoryProtocol: AnyObject {
    func observeProjects(
        uid: String,
        onChange: @escaping ([Project]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> RepositoryListener
    func saveProjectInfo(_ project: Project, uid: String) throws
    func deleteProject(id: String, uid: String)
    func saveRoom(_ room: Room, projectID: String, uid: String) throws
    func deleteRoom(id: String, projectID: String, uid: String)
    func saveUserProfile(uid: String, preferredUnit: UnitSystem, currencySymbol: String, isNewUser: Bool)
    func fetchPricingPresets() async -> [PricingPreset]
}

/// Converts Codable models to and from the plain JSON trees Realtime Database stores.
enum DatabaseCoding {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }()

    static func encode<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: encoder.encode(value), options: [.fragmentsAllowed])
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
        return try decoder.decode(T.self, from: data)
    }

    static func nowMillis() -> Double {
        (Date().timeIntervalSince1970 * 1000).rounded()
    }
}

/// Firebase Realtime Database implementation, scoped to `users/{uid}`.
///
/// Layout:
/// ```
/// appConfig/pricingPresets/tiers: [ { tierName, finish, avgPricePerLiter, defaultCoverage, currencySymbol } ]
/// users/{uid}: { createdAt, preferredUnit, currencySymbol,
///   projects/{projectId}: { name, currencySymbol, unitSystem, createdAt, updatedAt,
///     rooms/{roomId}: { …Room fields… } } }
/// ```
/// Writes are fire-and-forget: with disk persistence on, they apply to the local cache
/// immediately and sync when the device is back online.
final class RealtimeDatabaseRepository: ProjectRepositoryProtocol {
    private let database: Database
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AVlTConnect", category: "Database")

    init(database: Database = Database.database()) {
        self.database = database
    }

    private func userRef(_ uid: String) -> DatabaseReference {
        database.reference(withPath: "users/\(uid)")
    }

    private func projectRef(uid: String, projectID: String) -> DatabaseReference {
        userRef(uid).child("projects").child(projectID)
    }

    private func completion(_ action: String) -> (Error?, DatabaseReference) -> Void {
        { [log] error, _ in
            if let error {
                log.error("\(action, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Projects

    func observeProjects(
        uid: String,
        onChange: @escaping ([Project]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> RepositoryListener {
        let ref = userRef(uid).child("projects")
        ref.keepSynced(true)
        let handle = ref.observe(.value, with: { [log] snapshot in
            onChange(Self.decodeProjects(snapshot.value, log: log))
        }, withCancel: { [log] error in
            log.error("Projects listener cancelled: \(error.localizedDescription, privacy: .public)")
            onError(error)
        })
        return DatabaseListener(ref: ref, handle: handle)
    }

    func saveProjectInfo(_ project: Project, uid: String) throws {
        guard let values = try DatabaseCoding.encode(project) as? [String: Any] else { return }
        // updateChildValues keeps the existing `rooms` child intact.
        projectRef(uid: uid, projectID: project.id).updateChildValues(values, withCompletionBlock: completion("Save project"))
    }

    func deleteProject(id: String, uid: String) {
        projectRef(uid: uid, projectID: id).removeValue(completionBlock: completion("Delete project"))
    }

    // MARK: Rooms

    func saveRoom(_ room: Room, projectID: String, uid: String) throws {
        let value = try DatabaseCoding.encode(room)
        projectRef(uid: uid, projectID: projectID).updateChildValues([
            "rooms/\(room.id)": value,
            "updatedAt": DatabaseCoding.nowMillis(),
        ], withCompletionBlock: completion("Save room"))
    }

    func deleteRoom(id: String, projectID: String, uid: String) {
        projectRef(uid: uid, projectID: projectID).updateChildValues([
            "rooms/\(id)": NSNull(),
            "updatedAt": DatabaseCoding.nowMillis(),
        ], withCompletionBlock: completion("Delete room"))
    }

    // MARK: User profile & config

    func saveUserProfile(uid: String, preferredUnit: UnitSystem, currencySymbol: String, isNewUser: Bool) {
        var values: [String: Any] = [
            "preferredUnit": preferredUnit.rawValue,
            "currencySymbol": currencySymbol,
        ]
        if isNewUser {
            values["createdAt"] = ServerValue.timestamp()
        }
        userRef(uid).updateChildValues(values, withCompletionBlock: completion("Save profile"))
    }

    func fetchPricingPresets() async -> [PricingPreset] {
        let ref = database.reference(withPath: "appConfig/pricingPresets/tiers")
        let log = self.log
        return await withCheckedContinuation { continuation in
            let once = ResumeOnce(continuation)
            ref.observeSingleEvent(of: .value, with: { snapshot in
                once.resume(Self.decodePresets(snapshot.value))
            }, withCancel: { error in
                log.notice("Pricing presets unavailable: \(error.localizedDescription, privacy: .public)")
                once.resume([])
            })
            // Offline with an empty cache, RTDB waits for the server; fall back to bundled presets.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { once.resume([]) }
        }
    }

    // MARK: Decoding

    static func decodeProjects(_ value: Any?, log: Logger? = nil) -> [Project] {
        guard let nodes = value as? [String: Any] else { return [] }
        var projects: [Project] = []
        for (key, raw) in nodes {
            guard var node = raw as? [String: Any] else { continue }
            let roomNodes = node.removeValue(forKey: "rooms") as? [String: Any] ?? [:]
            do {
                var project = try DatabaseCoding.decode(Project.self, from: node)
                project.id = key
                project.rooms = roomNodes.compactMap { roomKey, roomRaw -> Room? in
                    guard var room = try? DatabaseCoding.decode(Room.self, from: roomRaw) else {
                        log?.error("Skipping unreadable room \(roomKey, privacy: .public)")
                        return nil
                    }
                    room.id = roomKey
                    return room
                }
                .sorted { $0.createdAt < $1.createdAt }
                projects.append(project)
            } catch {
                log?.error("Skipping unreadable project \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return projects.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func decodePresets(_ value: Any?) -> [PricingPreset] {
        let items: [Any]
        if let array = value as? [Any] {
            items = array
        } else if let dict = value as? [String: Any] {
            items = dict.keys.sorted().compactMap { dict[$0] }
        } else {
            return []
        }
        return items.compactMap { try? DatabaseCoding.decode(PricingPreset.self, from: $0) }
    }
}

private final class DatabaseListener: RepositoryListener {
    private let ref: DatabaseReference
    private let handle: DatabaseHandle

    init(ref: DatabaseReference, handle: DatabaseHandle) {
        self.ref = ref
        self.handle = handle
    }

    func cancel() {
        ref.removeObserver(withHandle: handle)
    }
}

/// Resumes a continuation at most once (callback vs. timeout race).
private final class ResumeOnce<T>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: T) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
