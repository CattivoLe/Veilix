//
//  PasswordTools.swift
//  Veilix
//
//  A v4 image can be attacked offline, so the password is the real protection.
//  These two help people end up with a good one.
//

import Foundation

nonisolated enum PasswordGenerator {
    /// No i, l, o, 0 or 1, which are easy to confuse when the password is read
    /// out or copied by hand. Lowercase, because it has to be typed on a phone.
    private static let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
    private static let groupCount = 4
    private static let groupLength = 5

    /// For example `k7qmx-2pa9t-zrw4n-8hjcv`: about 99 bits of entropy.
    static func generate() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<groupCount)
            .map { _ in
                String((0..<groupLength).map { _ in alphabet.randomElement(using: &generator)! })
            }
            .joined(separator: "-")
    }
}

nonisolated enum PasswordStrength {
    /// Rough estimate of how hard a password is to guess, in bits. Charset size
    /// alone calls twenty a's excellent, so this also discounts what guessing
    /// tools try first: common words, keyboard walks, runs and repetition.
    static func estimatedBits(_ password: String) -> Double {
        let characters = Array(password.lowercased())
        guard !characters.isEmpty else { return 0 }

        let perCharacter = log2(Double(charsetSize(of: password)))

        // Characters a guesser would predict from the previous one cost next
        // to nothing.
        var bits = perCharacter
        for (previous, current) in zip(characters, characters.dropFirst()) {
            bits += isPredictable(current, after: previous) ? 1 : perCharacter
        }

        // Whatever the length, a few distinct characters repeated don't add up
        // to much: each repeat is only a choice among the ones already used.
        let distinct = Set(characters).count
        let repeats = characters.count - distinct
        bits = min(bits, Double(distinct) * perCharacter + Double(repeats) * log2(Double(distinct)))

        return min(bits, bitsAllowingForCommonWords(characters, perCharacter: perCharacter, upTo: bits))
    }

    // MARK: - Charset

    private static func charsetSize(of password: String) -> Int {
        var size = 0
        func has(_ test: (Character) -> Bool) -> Bool { password.contains(where: test) }
        func isLatin(_ c: Character) -> Bool { c.isASCII && c.isLetter }

        if has({ isLatin($0) && $0.isLowercase }) { size += 26 }
        if has({ isLatin($0) && $0.isUppercase }) { size += 26 }
        // Mostly Cyrillic in practice.
        if has({ !isLatin($0) && $0.isLetter && $0.isLowercase }) { size += 33 }
        if has({ !isLatin($0) && $0.isLetter && $0.isUppercase }) { size += 33 }
        if has({ $0.isNumber }) { size += 10 }
        if has({ !$0.isLetter && !$0.isNumber }) { size += 32 }
        return max(size, 2)
    }

    // MARK: - Runs and keyboard walks

    private static let keyboardRows = [
        "1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm",
        "йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю"
    ].map(Array.init)

    private static func isPredictable(_ current: Character, after previous: Character) -> Bool {
        if current == previous { return true }

        if let a = previous.unicodeScalars.first?.value,
           let b = current.unicodeScalars.first?.value,
           a == b + 1 || b == a + 1 {
            return true
        }

        return keyboardRows.contains { row in
            guard let a = row.firstIndex(of: previous), let b = row.firstIndex(of: current) else {
                return false
            }
            return abs(a - b) == 1
        }
    }

    // MARK: - Common words

    /// Not meant to be complete: the first things tried, in the languages the
    /// app ships in, including transliterations.
    private static let commonWords: Set<String> = [
        "password", "passwort", "qwerty", "letmein", "welcome", "admin", "login", "iloveyou",
        "monkey", "dragon", "master", "football", "baseball", "sunshine", "princess",
        "shadow", "superman", "batman", "michael", "secret", "trustno", "abc", "test", "hello",
        "пароль", "привет", "люблю", "любовь", "солнышко", "секрет", "мама", "наташа",
        "parol", "privet", "lubov", "lyubov", "sekret", "natasha",
        "лозинка", "шифра", "lozinka", "sifra", "volimte", "zdravo"
    ]

    private static let lookalikes: [Character: Character] = [
        "@": "a", "4": "a", "3": "e", "1": "i", "!": "i", "0": "o", "$": "s", "5": "s", "7": "t"
    ]

    private static func bitsAllowingForCommonWords(
        _ characters: [Character],
        perCharacter: Double,
        upTo bits: Double
    ) -> Double {
        let plain = String(characters.map { lookalikes[$0] ?? $0 })

        guard let word = commonWords
            .filter({ plain.contains($0) || String(characters).contains($0) })
            .max(by: { $0.count < $1.count })
        else {
            return bits
        }

        // The word counts as one guess from a short list, plus what's around it.
        let rest = max(0, characters.count - word.count)
        return min(bits, 10 + Double(rest) * perCharacter)
    }
}
