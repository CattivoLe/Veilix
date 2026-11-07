//
//  PasswordToolsTests.swift
//  VeilixTests
//

import XCTest
@testable import Veilix

final class PasswordStrengthTests: XCTestCase {
    private let weakLimit = 35.0
    private let strongFloor = 60.0
    private let excellentFloor = 90.0

    private func bits(_ password: String) -> Double {
        PasswordStrength.estimatedBits(password)
    }

    func testWhatGuessingToolsTryFirstIsWeak() {
        let cases = [
            "password", "Password1!", "password123", "P@ssw0rd", "PASSWORD",
            "qwerty", "qwerty123", "qwertyuiop", "letmein", "iloveyou",
            "12345678", "1234567890", "111111111", "abcdefgh",
            "пароль", "Пароль123", "пар0ль", "йцукен", "йцукенгшщз", "абвгдежз", "привет",
            "parol123", "lozinka", "sifra2024",
            "aaaaaaaaaaaaaaaaaaaaaaaa", "xzxzxzxzxzxzxzxz", "abababababab"
        ]
        for password in cases {
            XCTAssertLessThan(bits(password), weakLimit, password)
        }
    }

    func testLongRandomLookingPasswordsAreStrong() {
        for password in ["Tr0ub4dor&3xQ", "gT7#kP2!vL9q", "ю8Щк3ьЖп2фЛ"] {
            XCTAssertGreaterThanOrEqual(bits(password), strongFloor, password)
        }
    }

    func testPassphrasesAreExcellent() {
        XCTAssertGreaterThanOrEqual(bits("correct horse battery staple"), excellentFloor)
        XCTAssertGreaterThanOrEqual(bits("серый кот спит на тёплой батарее"), excellentFloor)
    }

    func testCommonWordInsideALongPasswordOnlyCountsAsOneGuess() {
        XCTAssertLessThan(bits("mypassword"), bits("mykljhgvcz"))
    }

    func testLengthHelpsWhenCharactersAreUnpredictable() {
        XCTAssertLessThan(bits("gkwpzt"), bits("gkwpztmvqxhd"))
    }

    func testEmpty() {
        XCTAssertEqual(bits(""), 0)
    }

    func testCaseOnlyAddsCharset() {
        XCTAssertGreaterThan(bits("gKwPzTmV"), bits("gkwpztmv"))
    }
}

final class PasswordGeneratorTests: XCTestCase {
    func testShape() {
        let parts = PasswordGenerator.generate().split(separator: "-")
        XCTAssertEqual(parts.count, 4)
        XCTAssertTrue(parts.allSatisfy { $0.count == 5 })
    }

    func testAvoidsCharactersThatAreEasyToConfuse() {
        for _ in 0..<200 {
            let password = PasswordGenerator.generate()
            for confusing in "il1o0" {
                XCTAssertFalse(password.contains(confusing), password)
            }
        }
    }

    func testAlwaysDifferent() {
        let passwords = Set((0..<200).map { _ in PasswordGenerator.generate() })
        XCTAssertEqual(passwords.count, 200)
    }

    /// The meter must not undersell the password the app itself suggests.
    func testGeneratedPasswordsRateExcellent() {
        for _ in 0..<500 {
            let password = PasswordGenerator.generate()
            XCTAssertGreaterThanOrEqual(PasswordStrength.estimatedBits(password), 90, password)
        }
    }

    func testGeneratedPasswordOpensItsImage() async throws {
        let password = PasswordGenerator.generate()
        let embedded = try await SteganographyService.encode(
            payload: .text("secret"),
            into: TestImages.photo(),
            options: .testing(.aesGCM, password: password)
        )
        let payload = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: password
        )
        XCTAssertEqual(payload.textValue, "secret")
    }
}
