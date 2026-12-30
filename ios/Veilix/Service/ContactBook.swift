//
//  ContactBook.swift
//  Veilix
//
//  People to exchange pictures with without a password. Pure data and rules;
//  `ContactStore` keeps it.
//

import Foundation

nonisolated struct Contact: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    /// Seals pictures for this person.
    var send: Data
    /// Opens pictures from this person.
    var receive: Data
}

nonisolated struct ContactBook: Codable, Equatable, Sendable {
    static let currentVersion = 1
    static let maxContacts = 100
    static let maxNameLength = 40

    enum Failure: Error, Equatable {
        case nameInvalid, nameTaken, full, newerVersion, damaged
    }

    private(set) var v = ContactBook.currentVersion
    private(set) var contacts: [Contact] = []

    /// Nil if nothing usable is left.
    static func normalizedName(_ name: String) -> String? {
        let clean = name.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= maxNameLength,
              !clean.unicodeScalars.contains(where: { $0.properties.generalCategory == .control || $0.properties.isBidiControl })
        else { return nil }
        return clean
    }

    private func checkedName(_ name: String, for id: UUID?) throws -> String {
        guard let name = Self.normalizedName(name) else { throw Failure.nameInvalid }
        let isTaken = contacts.contains { $0.id != id && $0.name.lowercased() == name.lowercased() }
        guard !isTaken else { throw Failure.nameTaken }
        return name
    }

    mutating func add(name: String, keys: ContactPairing.Keys) throws {
        guard contacts.count < Self.maxContacts else { throw Failure.full }
        let name = try checkedName(name, for: nil)
        contacts.append(Contact(name: name, send: keys.send, receive: keys.receive))
        sort()
    }

    mutating func rename(_ id: UUID, to name: String) throws {
        let name = try checkedName(name, for: id)
        guard let index = contacts.firstIndex(where: { $0.id == id }) else { return }
        contacts[index].name = name
        sort()
    }

    mutating func remove(_ id: UUID) {
        contacts.removeAll { $0.id == id }
    }

    private mutating func sort() {
        contacts.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
