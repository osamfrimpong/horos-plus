/*=========================================================================
 This file is part of the Horos Project (www.horosproject.org)

 Horos is free software: you can redistribute it and/or modify
 it under the terms of the GNU Lesser General Public License as published by
 the Free Software Foundation, version 3 of the License.

 Horos is distributed in the hope that it will be useful, but
 WITHOUT ANY WARRANTY EXPRESS OR IMPLIED, INCLUDING ANY WARRANTY OF
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE OR USE. See the
 GNU Lesser General Public License for more details.

 You should have received a copy of the GNU Lesser General Public License
 along with Horos. If not, see http://www.gnu.org/licenses/lgpl.html
 ============================================================================*/

import AppKit
import Observation
import SwiftUI

// MARK: - Live Theme & Appearance Observer

/// Observes HorosUITheme notifications so SwiftUI surfaces stay live-synchronized
/// with System / Dark / Light appearance changes and Lucide vs. Classic icon settings.
@Observable
@MainActor
public final class HorosThemeObserver {
    public static let shared = HorosThemeObserver()

    public var appearanceMode: HorosUIAppearanceMode
    public var useLegacyToolbarIcons: Bool
    public var revision: Int = 0

    private var observerToken: NSObjectProtocol?

    private init() {
        let theme = HorosUITheme.shared()
        self.appearanceMode = theme.appearanceMode
        self.useLegacyToolbarIcons = theme.useLegacyToolbarIcons

        self.observerToken = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.HorosUIThemeDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFromTheme()
            }
        }
    }

    public func refreshFromTheme() {
        let theme = HorosUITheme.shared()
        self.appearanceMode = theme.appearanceMode
        self.useLegacyToolbarIcons = theme.useLegacyToolbarIcons
        self.revision += 1
    }

    public var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .dark:
            return .dark
        case .light:
            return .light
        case .system:
            fallthrough
        @unknown default:
            return nil
        }
    }
}

// MARK: - Native macOS 26/27 Surface & Accent Helpers

public enum HorosDesignTokens {
    public static let toolbarIconSize: CGFloat = 18
    public static let compactToolbarIconSize: CGFloat = 16
    public static let controlCornerRadius: CGFloat = 8
    public static let pillCornerRadius: CGFloat = 10
    public static let panelPadding: CGFloat = 14
    public static let sectionSpacing: CGFloat = 12
}

/// Applies the user's selected Horos appearance mode seamlessly onto any hosted SwiftUI view.
public struct HorosAppearanceModifier: ViewModifier {
    private var theme = HorosThemeObserver.shared

    public func body(content: Content) -> some View {
        content
            .preferredColorScheme(theme.preferredColorScheme)
    }
}

public extension View {
    func horosThemed() -> some View {
        modifier(HorosAppearanceModifier())
    }
}

// MARK: - Reusable Native Components

/// Native status bar badge with optional progress indicator for async medical workflows.
public struct HorosStatusBar: View {
    public let text: String
    public let isBusy: Bool
    public let symbolName: String?

    public init(text: String, isBusy: Bool = false, symbolName: String? = nil) {
        self.text = text
        self.isBusy = isBusy
        self.symbolName = symbolName
    }

    public var body: some View {
        HStack(spacing: 6) {
            if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.8)
            } else if let symbolName {
                Image(systemName: symbolName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// Crisp capsule badge for DICOM modalities (CT, MR, PT, DX, US, etc.) and counts.
public struct HorosBadge: View {
    public let text: String
    public let tint: Color

    public init(_ text: String, tint: Color = .accentColor) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.14), in: Capsule())
            .foregroundStyle(tint)
    }
}

/// Reusable modality color mapping for clinical tables.
public func horosModalityTint(_ modality: String) -> Color {
    switch modality.uppercased().trimmingCharacters(in: .whitespaces) {
    case "CT": return .blue
    case "MR": return .purple
    case "PT", "PET": return .orange
    case "US": return .teal
    case "DX", "CR", "XA", "RF": return .cyan
    case "MG": return .pink
    case "SEG", "SR": return .green
    default: return .secondary
    }
}

// MARK: - Safe AppKit View Hosting Slot inside SwiftUI

/// Hosts an existing AppKit `NSView` (such as a third-party plugin's custom toolbar view
/// or legacy NSMatrix/NSPopUpButton control) inside a SwiftUI layout without breaking
/// target/action chains or Auto Layout / autoresizing behavior.
public struct HorosAppKitViewSlot: NSViewRepresentable {
    public final class ContainerView: NSView {
        weak var hostedView: NSView?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            translatesAutoresizingMaskIntoConstraints = true
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
        }

        func mount(_ view: NSView?, preferredSize: CGSize) {
            if hostedView === view {
                if let view, view.superview !== self {
                    attach(view, preferredSize: preferredSize)
                } else if let view {
                    centerView(view, preferredSize: preferredSize)
                }
                return
            }

            if let existing = hostedView, existing.superview === self {
                existing.removeFromSuperview()
            }
            hostedView = view
            if let view {
                attach(view, preferredSize: preferredSize)
            }
        }

        private func attach(_ view: NSView, preferredSize: CGSize) {
            if view.superview !== self {
                view.removeFromSuperview()
                view.translatesAutoresizingMaskIntoConstraints = true
                addSubview(view)
            }
            centerView(view, preferredSize: preferredSize)
        }

        private func centerView(_ view: NSView, preferredSize: CGSize) {
            let w = min(preferredSize.width, max(bounds.width, preferredSize.width))
            let h = min(preferredSize.height, max(bounds.height, preferredSize.height))
            let x = floor((bounds.width - w) * 0.5)
            let y = floor((bounds.height - h) * 0.5)
            let target = NSRect(x: max(0, x), y: max(0, y), width: w, height: h)
            if !NSEqualRects(view.frame, target) {
                view.frame = target
            }
        }

        public override func layout() {
            super.layout()
            if let view = hostedView, view.superview === self {
                let s = view.frame.size
                let x = floor((bounds.width - s.width) * 0.5)
                let y = floor((bounds.height - s.height) * 0.5)
                view.frame = NSRect(x: max(0, x), y: max(0, y), width: s.width, height: s.height)
            }
        }
    }

    public let view: NSView
    public let naturalSize: CGSize
    public let fallbackTooltip: String?

    public init(view: NSView, naturalSize: CGSize, fallbackTooltip: String? = nil) {
        self.view = view
        self.naturalSize = naturalSize
        self.fallbackTooltip = fallbackTooltip
    }

    public func makeNSView(context: Context) -> ContainerView {
        let container = ContainerView(frame: NSRect(origin: .zero, size: naturalSize))
        container.mount(view, preferredSize: naturalSize)
        container.toolTip = fallbackTooltip
        return container
    }

    public func updateNSView(_ nsView: ContainerView, context: Context) {
        nsView.mount(view, preferredSize: naturalSize)
        let nextTip = (fallbackTooltip?.isEmpty == false) ? fallbackTooltip : nil
        if nsView.toolTip != nextTip {
            nsView.toolTip = nextTip
        }
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: ContainerView, context: Context) -> CGSize? {
        naturalSize
    }
}
