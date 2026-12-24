import UIKit

/// Stores room visualization photos in Documents/Visualizations. Photos never leave the device;
/// only their file names are synced.
final class LocalImageStore: @unchecked Sendable {
    private let directory: URL
    private let fileManager = FileManager.default
    /// File names are unique and never rewritten, so decoded images can be cached safely.
    private let cache = NSCache<NSString, UIImage>()

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Visualizations", isDirectory: true)
        self.directory = base
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    }

    func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    func image(named fileName: String?) -> UIImage? {
        guard let fileName, !fileName.isEmpty else { return nil }
        if let cached = cache.object(forKey: fileName as NSString) { return cached }
        guard let image = UIImage(contentsOfFile: url(for: fileName).path) else { return nil }
        cache.setObject(image, forKey: fileName as NSString)
        return image
    }

    enum Kind: String {
        case before
        case after
    }

    /// Saves a JPEG and returns its file name.
    func save(_ image: UIImage, roomID: String, kind: Kind) throws -> String {
        let name = "\(roomID)-\(Int(Date().timeIntervalSince1970 * 1000))-\(kind.rawValue).jpg"
        guard let data = image.jpegData(compressionQuality: 0.85) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url(for: name), options: .atomic)
        return name
    }

    /// Copies an image file (used when duplicating a room) and returns the new name.
    func duplicate(_ fileName: String?, newRoomID: String) -> String? {
        guard let fileName, fileManager.fileExists(atPath: url(for: fileName).path) else { return nil }
        let suffix = fileName.hasSuffix("-before.jpg") ? "before" : "after"
        let newName = "\(newRoomID)-\(Int(Date().timeIntervalSince1970 * 1000))-\(suffix).jpg"
        do {
            try fileManager.copyItem(at: url(for: fileName), to: url(for: newName))
            return newName
        } catch {
            return nil
        }
    }

    /// Removes every saved photo.
    func deleteAll() {
        cache.removeAllObjects()
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files { try? fileManager.removeItem(at: file) }
    }

    func delete(_ fileNames: [String?]) {
        for name in fileNames.compactMap({ $0 }) where !name.isEmpty {
            cache.removeObject(forKey: name as NSString)
            try? fileManager.removeItem(at: url(for: name))
        }
    }
}
