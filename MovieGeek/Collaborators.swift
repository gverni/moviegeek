import Foundation

struct Collaborator: Identifiable, Sendable {
    let id: Int
    let name: String
    var profilePath: String?
    var characters: [String] = []
    var jobs: [String] = []

    var roles: String { (characters + jobs).joined(separator: " · ") }

    func matches(_ term: String) -> Bool {
        term.isEmpty || name.localizedStandardContains(term) || roles.localizedStandardContains(term)
    }
}

extension Credits {
    var hasSelectablePeople: Bool {
        cast.contains { $0.id != nil } || crew.contains { $0.id != nil }
    }

    // Keep billing order, put the principal filmmakers first among crew, and
    // combine credits by TMDB person ID even when someone worked on both sides.
    var collaborators: [Collaborator] {
        var people: [Collaborator] = []
        var offsets: [Int: Int] = [:]

        func index(id: Int, name: String, path: String?) -> Int {
            if let offset = offsets[id] {
                if people[offset].profilePath == nil { people[offset].profilePath = path }
                return offset
            }
            let offset = people.count
            offsets[id] = offset
            people.append(Collaborator(id: id, name: name, profilePath: path))
            return offset
        }

        for actor in billedCast {
            guard let id = actor.id else { continue }
            let offset = index(id: id, name: actor.name, path: actor.profilePath)
            let character = actor.character?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let role = character.isEmpty ? "Cast" : character
            if !people[offset].characters.contains(role) {
                people[offset].characters.append(role)
            }
        }
        for member in directors + writers + cinematographers + crew {
            guard let id = member.id else { continue }
            let offset = index(id: id, name: member.name, path: member.profilePath)
            if !people[offset].jobs.contains(member.job) {
                people[offset].jobs.append(member.job)
            }
        }
        return people
    }
}
