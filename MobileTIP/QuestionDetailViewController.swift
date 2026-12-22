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
    @IBOutlet weak var contentTextView: UITextView!
    @IBOutlet weak var hintsTextView: UITextView!
    @IBOutlet weak var likesLabel: UILabel!
    @IBOutlet weak var dislikesLabel: UILabel!

    @IBAction func showSolution(_ sender: Any) {
        guard question?.solution?.content?.isEmpty == false else {
            let alert = UIAlertController(title: "No Solution", message: "This problem doesn't have a public solution available.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
            return
        }
    }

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

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if segue.identifier == "ShowSolution" {
            guard let destination = segue.destination as? SolutionViewController else { return }
            destination.solutionHTML = question?.solution?.content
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

        if let content = question.content {
            contentTextView.text = content.htmlToPlainText
        } else if question.paidOnly == true {
            contentTextView.text = "This is a LeetCode Premium question, so its description isn't available."
        } else {
            contentTextView.text = "No description available."
        }

        if let hints = question.hints, !hints.isEmpty {
            let hintsHTML = hints.enumerated()
                .map { index, hint in "<p>Hint \(index + 1): \(hint)</p>" }
                .joined()
            hintsTextView.text = hintsHTML.htmlToPlainText
        } else {
            hintsTextView.text = "No hints :/"
        }

        likesLabel.text = "Likes 👍✅: \(question.likes.map(String.init) ?? "n/a")"
        dislikesLabel.text = "Dislikes 👎🚫: \(question.dislikes.map(String.init) ?? "n/a")"
    }
}
