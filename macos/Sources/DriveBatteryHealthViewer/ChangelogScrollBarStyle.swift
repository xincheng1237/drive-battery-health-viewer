import AppKit
import SwiftUI

/// Apply the fixed-width AppKit scrollbar to the changelog's enclosing scroll view.
struct ChangelogScrollBarStyle: NSViewRepresentable {
    func makeNSView(context: Context) -> ConfigurationView {
        ConfigurationView()
    }

    func updateNSView(_ view: ConfigurationView, context: Context) {
        view.configureScrollView()
    }

    final class ConfigurationView: NSView {
        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            configureScrollView()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configureScrollView()
        }

        func configureScrollView() {
            guard let scrollView = enclosingScrollView else { return }
            if scrollView.scrollerStyle != .legacy {
                scrollView.scrollerStyle = .legacy
            }
            if !scrollView.autohidesScrollers {
                scrollView.autohidesScrollers = true
            }
        }
    }
}
