import SwiftUI
import UIKit
import AdCore
import AdRuntime
import AdSwiftUI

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
        .background(ConsentPresenter { controller in
            presenter = controller
            Task { await configuration.consent.gather(from: controller) }
        }.frame(width: 0, height: 0))
    }
}

private struct ConsentPresenter: UIViewControllerRepresentable {
    let appeared: @MainActor (UIViewController) -> Void
    func makeUIViewController(context: Context) -> Controller { let c = Controller(); c.appeared = appeared; return c }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.appeared = appeared }
    @MainActor final class Controller: UIViewController {
        var appeared: (@MainActor (UIViewController) -> Void)?
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); appeared?(self) }
    }
}
