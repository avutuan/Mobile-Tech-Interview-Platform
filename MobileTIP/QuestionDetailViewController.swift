//
//  QuestionDetailViewController.swift
//  MobileTIP
//
//  Created by Tuan Vu on 4/24/25.
//

import UIKit

class QuestionDetailViewController: UIViewController {

    @IBOutlet weak var titleLabel: UILabel!
    @IBOutlet weak var difficultyLabel: UILabel!
    @IBOutlet weak var contentView: HTMLContentView!
    @IBOutlet weak var likesLabel: UILabel!
    @IBOutlet weak var dislikesLabel: UILabel!

    /// Set this when the full question is already loaded…
    var question: Question?
    /// …or this, to fetch it.
    var titleSlug: String?

    private var isLoading = false
    private var loadError: Error?

    override func viewDidLoad() {
        super.viewDidLoad()

        if let question {
            updateUI(with: question)
        } else {
            fetchQuestion()
        }
    }

    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
        guard identifier == "ShowSolution" else { return true }

        if question?.solution?.content?.isEmpty == false {
            return true
        }
        let alert = UIAlertController(title: "No Solution", message: "This problem doesn't have a public solution available.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
        return false
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if segue.identifier == "ShowSolution" {
            guard let destination = segue.destination as? SolutionViewController else { return }
            destination.solutionMarkdown = question?.solution?.content
            destination.titleSlug = question?.titleSlug
        }
    }

    private func fetchQuestion() {
        guard let titleSlug else { return }

        isLoading = true
        loadError = nil
        setNeedsUpdateContentUnavailableConfiguration()

        Task { [weak self] in
            let result = await Result { try await LeetCodeAPI.question(titleSlug: titleSlug) }
            guard let self else { return }

            self.isLoading = false
            switch result {
            case .success(let question):
                self.question = question
                self.updateUI(with: question)
            case .failure(let error):
                self.loadError = error
            }
            self.setNeedsUpdateContentUnavailableConfiguration()
        }
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        if isLoading {
            var configuration = UIContentUnavailableConfiguration.loading()
            configuration.background.backgroundColor = .systemBackground
            contentUnavailableConfiguration = configuration
        } else if let loadError {
            var configuration = UIContentUnavailableConfiguration.empty()
            configuration.image = UIImage(systemName: "wifi.exclamationmark")
            configuration.text = "Couldn't load this question"
            configuration.secondaryText = loadError.localizedDescription
            var button = UIButton.Configuration.borderedProminent()
            button.title = "Try Again"
            configuration.button = button
            configuration.background.backgroundColor = .systemBackground
            configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.fetchQuestion() }
            contentUnavailableConfiguration = configuration
        } else {
            contentUnavailableConfiguration = nil
        }
    }

    private func updateUI(with question: Question) {
        titleLabel.text = question.title
        difficultyLabel.text = question.difficulty

        var html: String
        if let content = question.content {
            html = content
        } else if question.paidOnly == true {
            html = "<p>This is a LeetCode Premium question, so its description isn't available.</p>"
        } else {
            html = "<p>No description available.</p>"
        }

        // Collapsed so hints don't give the answer away.
        for (index, hint) in (question.hints ?? []).enumerated() {
            html += "<details><summary>Hint \(index + 1)</summary>\(hint)</details>"
        }

        contentView.showHTML(html, baseURL: URL(string: "https://leetcode.com/problems/\(question.titleSlug)/"))

        likesLabel.text = "Likes 👍✅: \(question.likes.map(String.init) ?? "n/a")"
        dislikesLabel.text = "Dislikes 👎🚫: \(question.dislikes.map(String.init) ?? "n/a")"
    }
}
