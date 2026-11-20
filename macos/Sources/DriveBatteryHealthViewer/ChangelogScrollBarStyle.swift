import AppKit
import QuartzCore
import SwiftUI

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
            if !(scrollView.verticalScroller is ThumbScroller), let original = scrollView.verticalScroller {
                let scroller = ThumbScroller(frame: original.frame)
                scroller.controlSize = original.controlSize
                scrollView.verticalScroller = scroller
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            if !scrollView.autohidesScrollers {
                scrollView.autohidesScrollers = true
            }
        }
    }

    final class ThumbScroller: NSScroller {
        let thumb = CALayer()
        private var hoverArea: NSTrackingArea?
        private var isHovered = false
        private static let compactScale = 0.5
        private static let hoverAnimationKey = "thumbWidth"

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            thumb.setAffineTransform(CGAffineTransform(scaleX: Self.compactScale, y: 1))
            layer?.addSublayer(thumb)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override var isOpaque: Bool { false }

        override func draw(_ dirtyRect: NSRect) {
            // Use the native knob's vertical geometry and interaction, and draw only its thumb.
            let rect = convertToLayer(self.rect(for: .knob))
            let width = min(11, rect.width)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            thumb.isHidden = !isEnabled || knobProportion >= 1 || rect.isEmpty
            thumb.bounds = CGRect(x: 0, y: 0, width: width, height: rect.height)
            thumb.position = CGPoint(x: rect.midX, y: rect.midY)
            thumb.cornerRadius = width / 2
            effectiveAppearance.performAsCurrentDrawingAppearance {
                thumb.backgroundColor = NSColor.labelColor.withAlphaComponent(0.42).cgColor
            }
            CATransaction.commit()
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let hoverArea { removeTrackingArea(hoverArea) }
            let area = NSTrackingArea(rect: .zero,
                                      options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect, .enabledDuringMouseDrag],
                                      owner: self)
            addTrackingArea(area)
            hoverArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            setHovered(true)
        }

        override func mouseExited(with event: NSEvent) {
            setHovered(false)
        }

        override func trackKnob(with event: NSEvent) {
            super.trackKnob(with: event)
            if let window {
                setHovered(visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)))
            }
        }

        private func setHovered(_ hovered: Bool) {
            guard isHovered != hovered else { return }
            isHovered = hovered
            let current = thumb.presentation()?.affineTransform().a ?? thumb.affineTransform().a
            let target = hovered ? 1 : Self.compactScale
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            thumb.setAffineTransform(CGAffineTransform(scaleX: target, y: 1))
            thumb.removeAnimation(forKey: Self.hoverAnimationKey)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let animation = CABasicAnimation(keyPath: "transform.scale.x")
                animation.fromValue = current
                animation.toValue = target
                animation.duration = 0.12
                animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
                thumb.add(animation, forKey: Self.hoverAnimationKey)
            }
            CATransaction.commit()
        }
    }
}
