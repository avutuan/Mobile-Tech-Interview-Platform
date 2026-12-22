//
//  FinishedStore.swift
//  MobileTIP
//

import Foundation

/// The bits of a question the Finished tab needs to draw a row.
struct FinishedQuestion: Codable, Equatable {
    let titleSlug: String
    let title: String
    let difficulty: String
    /// Acceptance rate as a percentage (0–100).
    let acRatePercent: Double
}

/// Persists which questions the user has marked as finished, keyed by `titleSlug`.
enum FinishedStore {
    private static let key = "FinishedQuestions.v2"
    private static let legacyKey = "Finished"

    static func all() -> [FinishedQuestion] {
        let defaults = UserDefaults.standard
        // The old format stored whole `Question` values and was never released; drop it.
        defaults.removeObject(forKey: legacyKey)

        guard let data = defaults.data(forKey: key),
              let questions = try? JSONDecoder().decode([FinishedQuestion].self, from: data) else {
            return []
        }
        return questions
    }

    static func isFinished(_ titleSlug: String) -> Bool {
        all().contains { $0.titleSlug == titleSlug }
    }

    static func setFinished(_ question: FinishedQuestion, _ finished: Bool) {
        var questions = all().filter { $0.titleSlug != question.titleSlug }
        if finished {
            questions.append(question)
        }
        save(questions)
    }

    private static func save(_ questions: [FinishedQuestion]) {
        guard let data = try? JSONEncoder().encode(questions) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
