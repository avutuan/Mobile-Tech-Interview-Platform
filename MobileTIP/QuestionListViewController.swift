//
//  QuestionListViewController.swift
//  MobileTIP
//
//  Created by Tuan Vu on 4/24/25.
//

import UIKit

class QuestionListViewController: UIViewController, UITableViewDataSource {

    @IBOutlet weak var tableView: UITableView!

    private var dailyQuestion: DailyQuestion?
    private var questions: [Question] = []
    private var isLoading = false
    private var loadError: Error?
    private var loadTask: Task<Void, Never>?

    /// The daily question (if loaded) followed by the question list.
    private var rows: [Question] {
        (dailyQuestion.map { [$0.question] } ?? []) + questions
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.dataSource = self

        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        tableView.refreshControl = refreshControl

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )

        load()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        if let selectedIndexPath = tableView.indexPathForSelectedRow {
            tableView.deselectRow(at: selectedIndexPath, animated: animated)
        }

        // Finished state may have changed on the Finished tab.
        tableView.reloadData()
    }

    // MARK: - Loading

    private func load() {
        loadTask?.cancel()
        isLoading = true
        loadError = nil
        setNeedsUpdateContentUnavailableConfiguration()

        loadTask = Task { [weak self] in
            async let daily = Result { try await LeetCodeAPI.dailyQuestion() }
            async let list = Result { try await LeetCodeAPI.questionList() }
            // Run both requests at once and wait for each, whether or not the other fails.
            let (dailyResult, listResult) = await (daily, list)

            guard let self, !Task.isCancelled else { return }

            // Keep whatever loaded; only show the error screen if nothing did.
            if case .success(let dailyQuestion) = dailyResult {
                self.dailyQuestion = dailyQuestion
                DailyReminder.dailyQuestionLoaded(dailyQuestion.question)
            }
            if case .success(let questions) = listResult {
                self.questions = questions
            }
            if case .failure(let error) = dailyResult {
                self.loadError = error
            } else if case .failure(let error) = listResult {
                self.loadError = error
            }

            self.isLoading = false
            self.tableView.refreshControl?.endRefreshing()
            self.tableView.reloadData()
            self.setNeedsUpdateContentUnavailableConfiguration()

            // The error screen only covers an empty list, so tell the user some other way.
            if let error = self.loadError, !self.rows.isEmpty {
                self.showRefreshFailedAlert(error)
            }
        }
    }

    private func showRefreshFailedAlert(_ error: Error) {
        guard presentedViewController == nil else { return }
        let alert = UIAlertController(title: "Couldn't refresh questions", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        alert.addAction(UIAlertAction(title: "Try Again", style: .default) { [weak self] _ in self?.load() })
        present(alert, animated: true)
    }

    @objc private func refreshPulled() {
        load()
    }

    @objc private func appWillEnterForeground() {
        // LeetCode's daily question changes at midnight UTC.
        if dailyQuestion?.date != Self.todayUTC() {
            load()
        }
    }

    private static func todayUTC() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        guard rows.isEmpty else {
            contentUnavailableConfiguration = nil
            return
        }

        if isLoading {
            var configuration = UIContentUnavailableConfiguration.loading()
            configuration.background.backgroundColor = .systemBackground
            contentUnavailableConfiguration = configuration
        } else if let loadError {
            var configuration = UIContentUnavailableConfiguration.empty()
            configuration.image = UIImage(systemName: "wifi.exclamationmark")
            configuration.text = "Couldn't load questions"
            configuration.secondaryText = loadError.localizedDescription
            var button = UIButton.Configuration.borderedProminent()
            button.title = "Try Again"
            configuration.button = button
            configuration.background.backgroundColor = .systemBackground
            configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.load() }
            contentUnavailableConfiguration = configuration
        } else {
            contentUnavailableConfiguration = nil
        }
    }

    // MARK: - Table view

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "QuestionCell", for: indexPath) as! QuestionCell

        let question = rows[indexPath.row]

        cell.configure(
            title: question.title,
            difficulty: question.difficulty,
            acRatePercent: question.acRate,
            isDaily: dailyQuestion != nil && indexPath.row == 0,
            isFinished: FinishedStore.isFinished(question.titleSlug)
        )
        cell.onFinishedToggled = { [weak tableView] finished in
            FinishedStore.setFinished(question.finishedEntry, finished)
            DailyReminder.reschedule()
            // The daily question can also appear further down the list; keep both rows in sync.
            tableView?.reloadData()
        }

        return cell
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        guard let selectedIndexPath = tableView.indexPathForSelectedRow,
              let detailViewController = segue.destination as? QuestionDetailViewController else { return }

        let question = rows[selectedIndexPath.row]
        if dailyQuestion != nil && selectedIndexPath.row == 0 {
            // The daily query already includes the full question.
            detailViewController.question = question
        } else {
            detailViewController.titleSlug = question.titleSlug
        }
    }
}
