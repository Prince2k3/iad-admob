import UIKit
import AdRuntime
import AdUIKit

@MainActor final class ArticleController: UIViewController {
    private let sponsor: AdBannerViewController
    init(ads: SceneAds) { sponsor = AdBannerViewController(placement: AdMobDemoConfiguration.sponsor, ads: ads); super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .systemBackground
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll)
        let title = UILabel(); title.text = "An article with a sponsor"; title.font = .preferredFont(forTextStyle: .title1); title.numberOfLines = 0
        let text = UILabel(); text.text = "Article content continues below the sponsor."; text.numberOfLines = 0
        addChild(sponsor)
        let stack = UIStackView(arrangedSubviews: [title, sponsor.view, text]); stack.axis = .vertical; stack.spacing = 24; stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack); sponsor.didMove(toParent: self)
        let height = sponsor.view.heightAnchor.constraint(equalToConstant: sponsor.occupiedHeight); height.isActive = true
        sponsor.onHeightChange = { [weak self] value in height.constant = value; self?.view.setNeedsLayout() }
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
    }
}
