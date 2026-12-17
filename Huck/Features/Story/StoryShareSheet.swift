//
//  StoryShareSheet.swift
//  Huck
//

import SwiftUI
import UIKit

/// The share sheet for a story. It sends the article, or for a text post the
/// Hacker News discussion, and offers a copy button for each of the story's
/// links in place of the system's single Copy.
///
/// UIKit's sheet rather than `ShareLink`, which can't add buttons of its own.
/// It's presented from whatever is frontmost, so it opens the same way from a
/// row's paperplane and from its long-press menu, which has gone by the time
/// the sheet is shown.
@MainActor
enum StoryShareSheet {
    static func present(_ story: StoryModel) {
        guard let presenter = frontmostViewController() else { return }
        var copyButtons: [UIActivity] = []
        if let article = story.contentURL {
            copyButtons.append(CopyLinkActivity(title: "Copy Article Link", systemImage: "link", url: article))
        }
        copyButtons.append(CopyLinkActivity(title: "Copy HN Link", systemImage: "text.bubble", url: story.hackerNewsURL))

        let sheet = UIActivityViewController(
            activityItems: [story.contentURL ?? story.hackerNewsURL],
            applicationActivities: copyButtons
        )
        sheet.excludedActivityTypes = [.copyToPasteboard]
        // On iPad the sheet is a popover, here centred on the screen as the
        // button that opened it may have gone with its menu.
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(sheet, animated: true)
    }

    /// The view controller on top of the active window, which presents the
    /// sheet.
    private static func frontmostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var controller = scene?.keyWindow?.rootViewController
        while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }
        return controller
    }
}

/// A share sheet button that copies a link.
private final nonisolated class CopyLinkActivity: UIActivity {
    private let title: String
    private let systemImage: String
    private let url: URL

    init(title: String, systemImage: String, url: URL) {
        self.title = title
        self.systemImage = systemImage
        self.url = url
    }

    override class var activityCategory: UIActivity.Category {
        .action
    }

    override var activityType: UIActivity.ActivityType? {
        UIActivity.ActivityType("com.spoorthyv.Huck.copy.\(title)")
    }

    override var activityTitle: String? {
        title
    }

    override var activityImage: UIImage? {
        UIImage(systemName: systemImage)
    }

    override func canPerform(withActivityItems activityItems: [Any]) -> Bool {
        true
    }

    override func perform() {
        UIPasteboard.general.url = url
        activityDidFinish(true)
    }
}
