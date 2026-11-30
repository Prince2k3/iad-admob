import UIKit
import Observation
import AdCore
import AdRuntime

@MainActor final class DemoController: UIViewController {
    private let ads: SceneAds
    private let status = UILabel()
    private let eligibility = UILabel()
    private let privacy = UIButton(type: .system)
    private var level = 1
    init(ads: SceneAds) { self.ads = ads; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .systemBackground
        let title = UILabel(); title.text = "iAd AdMob Demo"; title.font = .preferredFont(forTextStyle: .largeTitle)
        status.text = "Level 1 • Ready to play"; status.numberOfLines = 0; status.accessibilityIdentifier = "demo.outcome"
        eligibility.numberOfLines = 0; eligibility.accessibilityIdentifier = "demo.eligibility"
        let remove = UISwitch(); remove.accessibilityIdentifier = "demo.removeAds"; remove.addTarget(self, action: #selector(removeAds(_:)), for: .valueChanged)
        let label = UILabel(); label.text = "Remove ads"
        let removal = UIStackView(arrangedSubviews: [label, remove]); removal.distribution = .equalSpacing
        privacy.setTitle("Privacy options", for: .normal); privacy.addTarget(self, action: #selector(showPrivacy), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, status, button("Prepare Ad", "demo.prepare", #selector(prepareAd)), button("Next Level", "demo.next", #selector(nextLevel)), eligibility, privacy, removal])
        stack.axis = .vertical; stack.spacing = 24; stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24), stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24)])
        updatePrivacy()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { await AdMobDemoConfiguration.shared.consent.gather(from: self); updatePrivacy() }
    }
    private func updatePrivacy() {
        let consent = AdMobDemoConfiguration.shared.consent
        withObservationTracking {
            eligibility.text = consent.status; privacy.isHidden = !consent.privacyOptionsRequired
        } onChange: { [weak self] in Task { @MainActor in self?.updatePrivacy() } }
    }
    private func button(_ title: String, _ id: String, _ selector: Selector) -> UIButton {
        let button = UIButton(type: .system); button.setTitle(title, for: .normal); button.accessibilityIdentifier = id
        button.addTarget(self, action: selector, for: .touchUpInside); return button
    }
    @objc private func prepareAd() { Task { status.text = await ads.prepare(AdMobDemoConfiguration.completed) ? "Ad prepared" : "Ad unavailable" } }
    @objc private func nextLevel() { Task { let result = await ads.presentIfReady(AdMobDemoConfiguration.completed, opportunity: OpportunityID()); level += 1; status.text = "Level \(level) • \(result)" } }
    @objc private func removeAds(_ sender: UISwitch) { AdMobDemoConfiguration.shared.client.setDisabled(sender.isOn) }
    @objc private func showPrivacy() { Task { await AdMobDemoConfiguration.shared.consent.showPrivacyOptions(from: self) } }
}
