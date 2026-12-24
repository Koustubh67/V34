import Foundation
import Observation
import os

/// Single source of truth for the signed-in device's projects.
/// Owns the anonymous sign-in lifecycle and the live database listener, applies
/// writes optimistically, and queues writes made before sign-in finishes
/// (e.g. first launch with no signal).
@MainActor
@Observable
final class ProjectStore {
    enum SyncState: Equatable {
        case idle
        case connecting
        case waitingForNetwork
        case ready
    }

    private(set) var syncState: SyncState = .idle
    private(set) var uid: String?
    private(set) var projects: [Project] = []
    private(set) var hasLoadedProjects = false
    private(set) var pricingPresets: [PricingPreset] = PricingPresetCatalog.bundled
    private(set) var syncError: String?
    /// Projects started without the new-project form (a quick estimate). They stay on this
    /// device, out of the project list, until the user changes something in them; one left
    /// untouched is thrown away (see `discardDrafts(except:)`), so no empty project is left behind.
    private(set) var draftIDs: Set<String> = []

    @ObservationIgnored let imageStore: LocalImageStore
    @ObservationIgnored private let repository: ProjectRepositoryProtocol?
    @ObservationIgnored private let auth: AuthServicing?
    @ObservationIgnored private var listener: RepositoryListener?
    @ObservationIgnored private var pendingWrites: [(String) -> Void] = []
    @ObservationIgnored private var started = false
    @ObservationIgnored private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AVlTConnect", category: "ProjectStore")

    init(repository: ProjectRepositoryProtocol?, auth: AuthServicing?, imageStore: LocalImageStore) {
        self.repository = repository
        self.auth = auth
        self.imageStore = imageStore
    }

    // MARK: Lifecycle

    func start() async {
        guard !started else { return }
        started = true

        guard let auth, let repository else {
            // Preview / test mode: in-memory only.
            syncState = .ready
            hasLoadedProjects = true
            return
        }

        syncState = .connecting
        var delay: UInt64 = 2
        var session: AuthSession?
        while session == nil {
            do {
                session = try await auth.signInSilently()
            } catch {
                log.notice("Anonymous sign-in failed, retrying: \(error.localizedDescription, privacy: .public)")
                syncState = .waitingForNetwork
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                delay = min(delay * 2, 30)
            }
        }
        guard let session else { return }

        uid = session.uid
        repository.saveUserProfile(
            uid: session.uid,
            preferredUnit: AppPreferences.unitSystem,
            currencySymbol: AppPreferences.currencySymbol,
            isNewUser: session.isNewUser
        )

        let queued = pendingWrites
        pendingWrites.removeAll()
        queued.forEach { $0(session.uid) }

        listener = repository.observeProjects(uid: session.uid, onChange: { [weak self] projects in
            Task { @MainActor in self?.applyRemote(projects) }
        }, onError: { [weak self] error in
            Task { @MainActor in
                self?.syncError = "Cloud sync is blocked (\(error.localizedDescription)). Check the Realtime Database rules."
                self?.hasLoadedProjects = true
            }
        })
        syncState = .ready

        let remotePresets = await repository.fetchPricingPresets()
        if !remotePresets.isEmpty {
            pricingPresets = remotePresets
        }
    }

    private func applyRemote(_ remote: [Project]) {
        // Drafts were never uploaded, so keep them on top of what the database sent.
        let remoteIDs = Set(remote.map(\.id))
        projects = projects.filter { draftIDs.contains($0.id) && !remoteIDs.contains($0.id) } + remote
        hasLoadedProjects = true
        syncError = nil
    }

    /// Runs a write now if signed in, otherwise queues it until sign-in completes.
    private func write(_ operation: @escaping (ProjectRepositoryProtocol, String) throws -> Void) {
        guard let repository else { return }
        let run: (String) -> Void = { [log] uid in
            do {
                try operation(repository, uid)
            } catch {
                log.error("Write failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        if let uid {
            run(uid)
        } else {
            pendingWrites.append(run)
        }
    }

    // MARK: Queries

    func project(id: String) -> Project? {
        projects.first { $0.id == id }
    }

    func room(id: String, projectID: String) -> Room? {
        project(id: projectID)?.rooms.first { $0.id == id }
    }

    func presets(for currencySymbol: String) -> [PricingPreset] {
        let matching = pricingPresets.filter { $0.currencySymbol == currencySymbol }
        if !matching.isEmpty { return matching }
        return PricingPresetCatalog.bundled.filter { $0.currencySymbol == currencySymbol }
    }

    // MARK: Projects

    @discardableResult
    func createProject(name: String, currencySymbol: String, unitSystem: UnitSystem) -> Project {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = Project(
            name: trimmed.isEmpty ? "My Paint Project" : trimmed,
            currencySymbol: currencySymbol,
            unitSystem: unitSystem
        )
        projects.insert(project, at: 0)
        write { try $0.saveProjectInfo(project, uid: $1) }
        return project
    }

    /// Starts a one-room project that is only kept once the user enters something in it.
    func createDraftProject(name: String, roomName: String, currencySymbol: String, unitSystem: UnitSystem) -> (project: Project, room: Room) {
        let room = PaintCalculatorEngine.makeRoom(name: roomName, unit: unitSystem)
        let project = Project(name: name, currencySymbol: currencySymbol, unitSystem: unitSystem, rooms: [room])
        projects.insert(project, at: 0)
        draftIDs.insert(project.id)
        return (project, room)
    }

    func isDraft(_ projectID: String) -> Bool {
        draftIDs.contains(projectID)
    }

    /// Throws away drafts the user has left without entering anything. `openProjectIDs` are
    /// still on screen, so those are kept for now.
    func discardDrafts(except openProjectIDs: Set<String>) {
        for id in draftIDs.subtracting(openProjectIDs) {
            deleteProject(id: id)
        }
    }

    /// The user changed a draft, so it becomes a real project: upload it with all its rooms.
    private func keepDraft(_ id: String) {
        guard draftIDs.remove(id) != nil, let project = project(id: id) else { return }
        write { repo, uid in
            try repo.saveProjectInfo(project, uid: uid)
            for room in project.rooms {
                try repo.saveRoom(room, projectID: id, uid: uid)
            }
        }
    }

    func renameProject(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[index].name = trimmed
        projects[index].updatedAt = Date()
        let updated = projects[index]
        if draftIDs.contains(id) {
            keepDraft(id)
        } else {
            write { try $0.saveProjectInfo(updated, uid: $1) }
        }
    }

    func deleteProject(id: String) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        let removed = projects.remove(at: index)
        imageStore.delete(removed.rooms.flatMap { [$0.visualization?.localBeforeImagePath, $0.visualization?.localAfterImagePath] })
        // A draft was never uploaded, so there's nothing to delete in the cloud.
        guard draftIDs.remove(id) == nil else { return }
        write { repo, uid in repo.deleteProject(id: id, uid: uid) }
    }

    /// Deletes every project and all saved room photos, here and in the cloud.
    func deleteAllProjects() {
        let ids = projects.map(\.id).filter { !draftIDs.contains($0) }
        projects.removeAll()
        draftIDs.removeAll()
        imageStore.deleteAll()
        for id in ids {
            write { repo, uid in repo.deleteProject(id: id, uid: uid) }
        }
    }

    // MARK: Rooms

    @discardableResult
    func addRoom(named name: String, to projectID: String) -> Room? {
        guard let project = project(id: projectID) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let room = PaintCalculatorEngine.makeRoom(name: trimmed.isEmpty ? "Room" : trimmed, unit: project.unitSystem)
        saveRoom(room, projectID: projectID)
        return room
    }

    func saveRoom(_ room: Room, projectID: String) {
        guard let pIndex = projects.firstIndex(where: { $0.id == projectID }) else { return }
        if let rIndex = projects[pIndex].rooms.firstIndex(where: { $0.id == room.id }) {
            guard projects[pIndex].rooms[rIndex] != room else { return }
            projects[pIndex].rooms[rIndex] = room
        } else {
            projects[pIndex].rooms.append(room)
        }
        projects[pIndex].updatedAt = Date()
        if draftIDs.contains(projectID) {
            keepDraft(projectID) // uploads every room, including this one
        } else {
            write { try $0.saveRoom(room, projectID: projectID, uid: $1) }
        }
    }

    @discardableResult
    func duplicateRoom(id: String, in projectID: String) -> Room? {
        guard let original = room(id: id, projectID: projectID) else { return nil }
        var copy = original
        copy.id = UUID().uuidString
        copy.name = original.name + " Copy"
        copy.createdAt = Date()
        copy.walls = original.walls.map { var w = $0; w.id = UUID().uuidString; return w }
        var wallIDMap: [String: String] = [:]
        for (old, new) in zip(original.walls, copy.walls) { wallIDMap[old.id] = new.id }
        copy.openings = original.openings.map {
            var o = $0
            o.id = UUID().uuidString
            o.wallID = o.wallID.flatMap { wallIDMap[$0] }
            return o
        }
        if var viz = copy.visualization {
            viz.localBeforeImagePath = imageStore.duplicate(viz.localBeforeImagePath, newRoomID: copy.id)
            viz.localAfterImagePath = imageStore.duplicate(viz.localAfterImagePath, newRoomID: copy.id)
            copy.visualization = viz
        }
        saveRoom(copy, projectID: projectID)
        return copy
    }

    func renameRoom(id: String, in projectID: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var room = room(id: id, projectID: projectID) else { return }
        room.name = trimmed
        saveRoom(room, projectID: projectID)
    }

    func deleteRoom(id: String, in projectID: String) {
        guard let pIndex = projects.firstIndex(where: { $0.id == projectID }),
              let rIndex = projects[pIndex].rooms.firstIndex(where: { $0.id == id }) else { return }
        let removed = projects[pIndex].rooms.remove(at: rIndex)
        projects[pIndex].updatedAt = Date()
        imageStore.delete([removed.visualization?.localBeforeImagePath, removed.visualization?.localAfterImagePath])
        guard !draftIDs.contains(projectID) else { return }
        write { repo, uid in repo.deleteRoom(id: id, projectID: projectID, uid: uid) }
    }

    // MARK: Preferences

    func updatePreferences(unit: UnitSystem, currencySymbol: String) {
        AppPreferences.unitSystem = unit
        AppPreferences.currencySymbol = currencySymbol
        write { repo, uid in
            repo.saveUserProfile(uid: uid, preferredUnit: unit, currencySymbol: currencySymbol, isNewUser: false)
        }
    }
}
