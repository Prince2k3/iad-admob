import SwiftUI
import UIKit
import AdCore
import AdRuntime
import AdSwiftUI
import AdMobConsent

@main struct AdMobDemoApp: App {
    var body: some Scene {
        WindowGroup { AdMobRoot().adHost(client: AdMobDemoConfiguration.shared.client) }
    }
}

private struct AdMobRoot: View {
    @Environment(\.sceneAds) private var ads
    @State private var removed = false
    @State private var outcome = "Ready to play"
    @State private var level = 1
    @State private var presenter: UIViewController?
    private var configuration: AdMobDemoConfiguration { .shared }
    var body: some View {
        VStack(spacing: 0) {
        TabView {
            NavigationStack {
                Form {
                    Section("Game") {
                        Text("Level \(level)")
                        Text(ads?.activity.canResumeActivity == true ? "Activity running" : "Activity paused")
                        Button("Prepare Ad") { Task { outcome = await ads?.prepare(AdMobDemoConfiguration.completed) == true ? "Ad prepared" : "Ad unavailable" } }.accessibilityIdentifier("demo.prepare")
                        Button("Next Level") {
                            Task {
                                if let ads { outcome = String(describing: await ads.presentIfReady(AdMobDemoConfiguration.completed, opportunity: OpportunityID())) }
                                level += 1
                            }
                        }.accessibilityIdentifier("demo.next")
                        Text(outcome).accessibilityIdentifier("demo.outcome")
                    }
                    Section("Privacy") {
                        Text(configuration.consent.status).accessibilityIdentifier("demo.eligibility")
                        if configuration.consent.privacyOptionsRequired {
                            Button("Privacy options") { if let presenter { Task { await configuration.consent.showPrivacyOptions(from: presenter) } } }
                        }
                        Toggle("Remove ads", isOn: $removed).accessibilityIdentifier("demo.removeAds")
                            .onChange(of: removed) { _, value in configuration.client.setDisabled(value) }
                    }
                }.navigationTitle("iAd AdMob Demo")
            }.tabItem { Label("Play", systemImage: "gamecontroller") }
            NavigationStack {
                ScrollView {
                    VStack(spacing: 24) {
                        Text("An article with a sponsor").font(.title)
                        AdBanner(AdMobDemoConfiguration.sponsor)
                        Text("Article content continues below the sponsor.")
                    }.padding()
                }.navigationTitle("Article")
            }.tabItem { Label("Article", systemImage: "doc.text") }
        }
        AdBanner(AdMobDemoConfiguration.footer)
        }
        .background(ConsentPresenter(ads: ads, consent: configuration.consent) { controller in
            if presenter !== controller { presenter = controller }
        }.frame(width: 0, height: 0))
    }
}

private struct ConsentPresenter: UIViewControllerRepresentable {
    let ads: SceneAds?
    let consent: AdMobConsentController
    let appeared: @MainActor (UIViewController) -> Void
    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.bind(ads: ads, consent: consent, appeared: appeared)
        return controller
    }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.bind(ads: ads, consent: consent, appeared: appeared)
    }
    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) { controller.unbind() }
    @MainActor final class Controller: UIViewController {
        private var ads: SceneAds?
        private var consent: AdMobConsentController?
        private var appeared: (@MainActor (UIViewController) -> Void)?
        func bind(ads: SceneAds?, consent: AdMobConsentController,
                  appeared: @escaping @MainActor (UIViewController) -> Void) {
            if self.ads !== ads || self.consent !== consent {
                unbind()
                self.ads = ads
                self.consent = consent
                if let ads { consent.registerScene(ads) }
            }
            self.appeared = appeared
            gatherIfAttached()
        }
        func unbind() {
            if let ads { consent?.unregisterScene(id: ads.id) }
            ads = nil
            consent = nil
        }
        private func gatherIfAttached() {
            guard let ads, viewIfLoaded?.window != nil, let consent else { return }
            Task { [weak self] in
                guard let self, self.consent === consent, self.ads === ads,
                      self.viewIfLoaded?.window != nil else { return }
                self.appeared?(self)
                await consent.gather(from: self)
            }
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            gatherIfAttached()
        }
    }
}
