import Foundation
import Observation

@MainActor
@Observable
final class ColorAdvisorViewModel {
    enum Phase: Equatable {
        case form
        case loading
        case results(AdvisorResult)
    }

    var room: RoomKind
    var light: WallLight = .average
    private(set) var moods: [WallMood] = []
    var notes = "" {
        didSet {
            if notes.count > AdvisorRequest.maxNotesLength { notes = String(notes.prefix(AdvisorRequest.maxNotesLength)) }
        }
    }
    private(set) var phase: Phase = .form
    /// The suggestion currently shown on the large wall preview.
    private(set) var selected: ColorSuggestion?

    private let advisor: any ColorAdvising
    private let offlineAdvisor: any ColorAdvising
    static let maxMoods = 3

    init(advisor: any ColorAdvising, offlineAdvisor: any ColorAdvising = LocalColorAdvisor(), room: RoomKind = .hall) {
        self.advisor = advisor
        self.offlineAdvisor = offlineAdvisor
        self.room = room
    }

    func isSelected(_ mood: WallMood) -> Bool { moods.contains(mood) }

    func toggle(_ mood: WallMood) {
        if let index = moods.firstIndex(of: mood) {
            moods.remove(at: index)
        } else if moods.count < Self.maxMoods {
            moods.append(mood)
        }
    }

    var request: AdvisorRequest {
        AdvisorRequest(
            room: room.rawValue,
            light: light,
            moods: moods,
            currentHex: nil,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var results: AdvisorResult? {
        if case .results(let result) = phase { return result }
        return nil
    }

    func select(_ suggestion: ColorSuggestion) { selected = suggestion }

    /// `online: false` never leaves the device (used until the user allows online ideas).
    func ask(online: Bool) async {
        phase = .loading
        do {
            let result = online
                ? try await advisor.suggestions(for: request)
                : try await offlineAdvisor.suggestions(for: request)
            phase = .results(result)
            selected = result.suggestions.first
        } catch {
            phase = .form
        }
    }

    /// Goes back to the questions. The previous ideas stay until new ones are requested.
    func editAnswers() { phase = .form }
}
