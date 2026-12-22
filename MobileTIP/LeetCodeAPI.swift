//
//  LeetCodeAPI.swift
//  MobileTIP
//

import Foundation

enum LeetCodeAPIError: LocalizedError {
    case badStatus(Int)
    case graphQL(String)
    case missingData
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .badStatus(let code):
            return "LeetCode returned an error (HTTP \(code))."
        case .graphQL(let message):
            return "LeetCode returned an error: \(message)"
        case .missingData:
            return "LeetCode didn't return this question."
        case .unexpectedResponse:
            return "LeetCode's response wasn't in the format the app expects."
        }
    }
}

/// Client for the public LeetCode GraphQL endpoint.
///
/// Every `Question` returned has `acRate` as a percentage (0–100).
enum LeetCodeAPI {
    private static let endpoint = URL(string: "https://leetcode.com/graphql")!

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()

    static func dailyQuestion() async throws -> DailyQuestion {
        let query = """
        query questionOfToday {
          activeDailyCodingChallengeQuestion {
            date
            question {
              questionId
              content
              acRate
              difficulty
              title
              titleSlug
              paidOnly: isPaidOnly
              codeSnippets { lang langSlug code }
              solution { content }
              stats
              hints
              likes
              dislikes
            }
          }
        }
        """
        let response = try await send(query, as: DailyChallengeWrapper.self)
        return response.activeDailyCodingChallengeQuestion
    }

    static func questionList(limit: Int = 20) async throws -> [Question] {
        let query = """
        query problemsetQuestionList($limit: Int) {
          problemsetQuestionListV2(categorySlug: "", limit: $limit, skip: 0) {
            questions {
              titleSlug
              title
              difficulty
              acRate
              paidOnly
            }
          }
        }
        """
        let response = try await send(query, variables: ["limit": limit], as: QuestionListData.self)
        // This query returns acRate as a 0–1 fraction; the others return a percentage.
        return response.problemsetQuestionListV2.questions.map { question in
            var question = question
            question.acRate *= 100
            return question
        }
    }

    static func question(titleSlug: String) async throws -> Question {
        let query = """
        query questionTitle($titleSlug: String!) {
          question(titleSlug: $titleSlug) {
            questionId
            content
            acRate
            hints
            title
            titleSlug
            difficulty
            paidOnly: isPaidOnly
            solution { content }
            likes
            dislikes
          }
        }
        """
        let response = try await send(query, variables: ["titleSlug": titleSlug], as: QuestionWrapper.self)
        // An unknown slug comes back as `question: null` rather than an error.
        guard let question = response.question else {
            throw LeetCodeAPIError.missingData
        }
        return question
    }

    private struct GraphQLResponse<T: Decodable>: Decodable {
        let data: T?
        let errors: [GraphQLError]?
    }

    private struct GraphQLError: Decodable {
        let message: String
    }

    private static func send<T: Decodable>(_ query: String, variables: [String: Any] = [:], as type: T.Type) async throws -> T {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw LeetCodeAPIError.badStatus(httpResponse.statusCode)
        }

        let decoded: GraphQLResponse<T>
        do {
            decoded = try JSONDecoder().decode(GraphQLResponse<T>.self, from: data)
        } catch is DecodingError {
            throw LeetCodeAPIError.unexpectedResponse
        }
        if let message = decoded.errors?.first?.message {
            throw LeetCodeAPIError.graphQL(message)
        }
        guard let result = decoded.data else {
            throw LeetCodeAPIError.missingData
        }
        return result
    }
}
