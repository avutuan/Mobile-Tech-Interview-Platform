//
//  QuestionCell.swift
//  MobileTIP
//
//  Created by Tuan Vu on 4/24/25.
//

import UIKit

class QuestionCell: UITableViewCell {

    @IBOutlet weak var titleLabel: UILabel!
    @IBOutlet weak var selectedButton: UIButton!
    @IBOutlet weak var difficultyLabel: UILabel!
    @IBOutlet weak var acRateLabel: UILabel!
    @IBOutlet weak var isDailyImageView: UIImageView!

    /// Called with the new finished state when the user taps the circle.
    var onFinishedToggled: ((Bool) -> Void)?

    override func awakeFromNib() {
        super.awakeFromNib()
        selectedButton.setImage(UIImage(systemName: "circle"), for: .normal)
        selectedButton.setImage(UIImage(systemName: "checkmark.circle.fill"), for: .selected)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onFinishedToggled = nil
    }

    func configure(title: String, difficulty: String, acRatePercent: Double, isDaily: Bool, isFinished: Bool) {
        titleLabel.text = title
        difficultyLabel.text = difficulty.uppercased()
        acRateLabel.text = String(format: "%.1f%%", acRatePercent)
        isDailyImageView.image = isDaily ? UIImage(systemName: "star.fill") : nil
        setFinishedAppearance(isFinished)
    }

    @IBAction func selectedTapped(_ sender: UIButton) {
        let finished = !sender.isSelected
        setFinishedAppearance(finished)
        onFinishedToggled?(finished)
    }

    private func setFinishedAppearance(_ finished: Bool) {
        selectedButton.isSelected = finished
        selectedButton.tintColor = finished ? .systemGreen : .tertiaryLabel
        selectedButton.accessibilityLabel = finished ? "Mark as not finished" : "Mark as finished"
    }

    override func setSelected(_ selected: Bool, animated: Bool) { }
    override func setHighlighted(_ highlighted: Bool, animated: Bool) { }
}
