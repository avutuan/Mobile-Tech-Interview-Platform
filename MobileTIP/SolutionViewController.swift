//
//  SolutionViewController.swift
//  MobileTIP
//
//  Created by Tuan Vu on 4/24/25.
//

import UIKit

class SolutionViewController: UIViewController {

    @IBOutlet weak var solutionView: HTMLContentView!

    var solutionMarkdown: String?
    var titleSlug: String?

    override func viewDidLoad() {
        super.viewDidLoad()

        guard let solutionMarkdown, !solutionMarkdown.isEmpty else {
            solutionView.showHTML("<p>No solution available.</p>", baseURL: nil)
            return
        }

        // Solution images use paths like "../Figures/…", relative to the problem's page.
        let problemURL = titleSlug.flatMap { URL(string: "https://leetcode.com/problems/\($0)/") }
        solutionView.showMarkdown(
            solutionMarkdown,
            baseURL: problemURL,
            fallbackURL: problemURL?.appendingPathComponent("editorial")
        )
    }
}
