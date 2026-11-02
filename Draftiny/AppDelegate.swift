import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        application.shortcutItems = AppQuickAction.available(infoDictionary: Bundle.main.infoDictionary).map {
            UIApplicationShortcutItem(type: $0.rawValue, localizedTitle: "Install Latest", localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "arrow.down.app"))
        }
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}
