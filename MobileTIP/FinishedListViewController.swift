//
//  FinishedListViewController.swift
//  MobileTIP
//
//  Created by Tuan Vu on 4/24/25.
//

import UIKit

class FinishedListViewController: UIViewController, UITableViewDataSource {
    @IBOutlet weak var tableView: UITableView!
    private var finishedQuestions: [FinishedQuestion] = []

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.dataSource = self
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        reload()
    }

    private func reload() {
        finishedQuestions = FinishedStore.all()
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return finishedQuestions.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "QuestionCell", for: indexPath) as! QuestionCell

        let question = finishedQuestions[indexPath.row]

        cell.configure(
            title: question.title,
            difficulty: question.difficulty,
            acRatePercent: question.acRatePercent,
            isDaily: false,
            isFinished: true
        )
        cell.onFinishedToggled = { [weak self] finished in
            FinishedStore.setFinished(question, finished)
            DailyReminder.reschedule()
            self?.reload()
        }

        return cell
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        guard let selectedIndexPath = tableView.indexPathForSelectedRow,
              let detailViewController = segue.destination as? QuestionDetailViewController else { return }

        detailViewController.titleSlug = finishedQuestions[selectedIndexPath.row].titleSlug
    }
}
