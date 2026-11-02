import UIKit

/// Owns the single window and performs Home Screen quick actions (merged from
/// the ios-ota-deploy `AppQuickActionSceneDelegate` template).
///
/// The window is built in code, with no storyboard, and the editor takes the
/// keyboard as soon as the window is visible: opening the app should land the
/// caret at the end of the draft with nothing to tap first.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var editor: EditorViewController?

    // A cold launch delivers the item before the scene is active, and opening a
    // URL then is unreliable, so it waits for the first activation.
    private var pendingAction: AppQuickAction?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        pendingAction = connectionOptions.shortcutItem.flatMap { AppQuickAction(shortcutType: $0.type) }

        guard let windowScene = scene as? UIWindowScene else { return }
        let editor = EditorViewController(store: .appDefault())
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = editor
        window.makeKeyAndVisible()
        self.window = window
        self.editor = editor
        editor.focusAtEnd()
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        editor?.focusAtEnd()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard let action = pendingAction else { return }
        pendingAction = nil
        perform(action)
    }

    func sceneWillResignActive(_ scene: UIScene) {
        editor?.flushSave()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        editor?.flushSave()
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        guard let action = AppQuickAction(shortcutType: shortcutItem.type) else {
            completionHandler(false)
            return
        }
        perform(action)
        completionHandler(true)
    }

    private func perform(_ action: AppQuickAction) {
        guard let url = action.url(infoDictionary: Bundle.main.infoDictionary) else { return }
        editor?.flushSave()
        UIApplication.shared.open(url) { opened in
            guard opened, action == .installLatest else { return }
            Self.exitForInstall()
        }
    }

    /// iOS replaces the app bundle under a running process, which crashes it and
    /// only starts the install once the user leaves the app. Exiting cleanly
    /// after the install prompt is up lets the install begin on its own.
    private static func exitForInstall() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            exit(0)
        }
    }
}
