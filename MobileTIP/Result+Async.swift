//
//  Result+Async.swift
//  MobileTIP
//

extension Result where Failure == Error {
    /// Async counterpart of `Result(catching:)`.
    init(catching body: () async throws -> Success) async {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}
