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

// MARK: - Toolbar Entry Model

private enum HorosToolbarEntryKind {
    case iconButton
    case customView
    case space
    case flexibleSpace
    case separator
}

private final class HorosToolbarEntryModel: Identifiable {
    let id: String
    let kind: HorosToolbarEntryKind
    weak var toolbarItem: NSToolbarItem?
    weak var customView: NSView?
    var naturalSize: CGSize
    var label: String
    var tooltip: String
    var icon: NSImage?
    var isEnabled: Bool
    var isActive: Bool
    var autoDividerBefore: Bool
    var hasOwnControlTooltips: Bool

    init(
        id: String,
        kind: HorosToolbarEntryKind,
        toolbarItem: NSToolbarItem?,
        customView: NSView? = nil,
        naturalSize: CGSize = .zero,
        label: String = "",
        tooltip: String = "",
        icon: NSImage? = nil,
        isEnabled: Bool = true,
        isActive: Bool = false,
        autoDividerBefore: Bool = false,
        hasOwnControlTooltips: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.toolbarItem = toolbarItem
        self.customView = customView
        self.naturalSize = naturalSize
        self.label = label
        self.tooltip = tooltip
        self.icon = icon
        self.isEnabled = isEnabled
        self.isActive = isActive
        self.autoDividerBefore = autoDividerBefore
        self.hasOwnControlTooltips = hasOwnControlTooltips
    }

    func estimatedWidth(showsLabels: Bool) -> CGFloat {
        switch kind {
        case .flexibleSpace:
            return 0
        case .space:
            return 14
        case .separator:
            return 13
        case .customView:
            var w = max(28, naturalSize.width + 6)
            if showsLabels && !label.isEmpty {
                let lw = (label as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 10, weight: .regular)]).width
                w = max(w, min(lw + 8, max(naturalSize.width + 16, 110)))
            }
            return ceil(w)
        case .iconButton:
            let minW: CGFloat = showsLabels ? 44 : 34
            if !showsLabels || label.isEmpty {
                return minW
            }
            let lw = (label as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 10, weight: .regular)]).width
            return ceil(max(minW, min(lw + 12, 92)))
        }
    }
}

@Observable
@MainActor
private final class HorosSwiftUIToolbarState {
    var entries: [HorosToolbarEntryModel] = []
    var showsLabels: Bool = true
    var useLegacyIcons: Bool = false
    var topContentInset: CGFloat = 0
    var hasTallCustomItem: Bool = false
    var syncRevision: Int = 0

    var onSetShowsLabels: ((Bool) -> Void)?
    var onBeginCustomization: (() -> Void)?

    var preferredBarHeight: CGFloat {
        if hasTallCustomItem {
            return showsLabels ? 68 : 54
        }
        return showsLabels ? 56 : 42
    }

    func invokeItem(_ item: NSToolbarItem) {
        guard item.isEnabled else { return }
        guard let action = item.action else { return }
        let target: Any? = item.target
        NSApp.sendAction(action, to: target, from: item)
    }
}

// MARK: - Objective-C Bridge for HorosModernToolbarHost

@objc(HorosSwiftUIToolbarBridge)
@MainActor
public final class HorosSwiftUIToolbarBridge: NSObject {
    @objc public weak var backingToolbar: NSToolbar?
    @objc public var onDisplayModeChanged: ((Bool) -> Void)?
    @objc public var onCustomizeRequested: (() -> Void)?

    private let state = HorosSwiftUIToolbarState()
    private let hosting: NSHostingView<HorosSwiftUIToolbarRootView>

    @objc public var view: NSView {
        hosting
    }

    @objc public var showsLabels: Bool {
        get { state.showsLabels }
        set { state.showsLabels = newValue }
    }

    @objc public var useLegacyIcons: Bool {
        get { state.useLegacyIcons }
        set { state.useLegacyIcons = newValue }
    }

    @objc public var topContentInset: CGFloat {
        get { state.topContentInset }
        set { state.topContentInset = newValue }
    }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosSwiftUIToolbarRootView(state: state))
        super.init()

        self.hosting.translatesAutoresizingMaskIntoConstraints = true
        self.hosting.autoresizingMask = [.width]

        state.onSetShowsLabels = { [weak self] show in
            guard let self else { return }
            self.state.showsLabels = show
            self.backingToolbar?.displayMode = show ? .iconAndLabel : .iconOnly
            self.onDisplayModeChanged?(show)
        }

        state.onBeginCustomization = { [weak self] in
            self?.onCustomizeRequested?()
        }
    }

    @objc public func preferredBarHeight() -> CGFloat {
        state.preferredBarHeight
    }

    @objc public func detachCustomItemViews() {
        for entry in state.entries where entry.kind == .customView {
            if let cv = entry.customView, cv.superview != nil {
                cv.removeFromSuperview()
            }
            entry.customView = nil
        }
        state.entries = []
        state.syncRevision += 1
    }

    @objc public func reloadItems() {
        detachCustomItemViews()
        state.hasTallCustomItem = false

        guard let tb = backingToolbar else {
            return
        }

        state.showsLabels = (tb.displayMode != .iconOnly)

        var built: [HorosToolbarEntryModel] = []
        var prevWasWideCluster = false
        var hasSeenVisible = false
        let selectedIdent = tb.selectedItemIdentifier

        for (index, item) in tb.items.enumerated() {
            let ident = item.itemIdentifier
            let uniqueID = "\(ident.rawValue)#\(index)"

            if ident == .flexibleSpace {
                built.append(HorosToolbarEntryModel(id: uniqueID, kind: .flexibleSpace, toolbarItem: item))
                prevWasWideCluster = false
                continue
            }
            if ident == .space {
                built.append(HorosToolbarEntryModel(id: uniqueID, kind: .space, toolbarItem: item))
                prevWasWideCluster = false
                continue
            }
            if ident.rawValue == "NSToolbarSeparatorItem" {
                built.append(HorosToolbarEntryModel(id: uniqueID, kind: .separator, toolbarItem: item))
                prevWasWideCluster = false
                continue
            }

            if let cv = item.view {
                HorosModernControls.modernizeToolbarCustomView(cv, forIdentifier: ident.rawValue)

                var natSize = cv.frame.size
                if natSize.width < 12 || natSize.height < 12 {
                    let fitting = cv.fittingSize
                    natSize.width = max(natSize.width, fitting.width)
                    natSize.height = max(natSize.height, fitting.height)
                }
                if natSize.height > 32 {
                    state.hasTallCustomItem = true
                }

                if cv.superview != nil {
                    cv.removeFromSuperview()
                }
                cv.translatesAutoresizingMaskIntoConstraints = true
                cv.autoresizingMask = []

                let isWide = natSize.width >= 76
                let hasOwnTooltips = HorosModernControls.customViewHasOwnControlTooltips(cv, forIdentifier: ident.rawValue)
                let entry = HorosToolbarEntryModel(
                    id: uniqueID,
                    kind: .customView,
                    toolbarItem: item,
                    customView: cv,
                    naturalSize: natSize,
                    label: item.label,
                    tooltip: HorosModernControls.toolTip(for: item),
                    isEnabled: item.isEnabled,
                    autoDividerBefore: hasSeenVisible && (isWide || prevWasWideCluster),
                    hasOwnControlTooltips: hasOwnTooltips
                )
                built.append(entry)
                prevWasWideCluster = isWide
                hasSeenVisible = true
            } else {
                let icon = HorosModernControls.modernIcon(
                    for: item,
                    pointSize: HorosDesignTokens.toolbarIconSize,
                    useLegacyIcons: state.useLegacyIcons
                )
                let entry = HorosToolbarEntryModel(
                    id: uniqueID,
                    kind: .iconButton,
                    toolbarItem: item,
                    label: item.label,
                    tooltip: HorosModernControls.toolTip(for: item),
                    icon: icon,
                    isEnabled: item.isEnabled,
                    isActive: selectedIdent != nil && selectedIdent == ident,
                    autoDividerBefore: hasSeenVisible && prevWasWideCluster
                )
                built.append(entry)
                prevWasWideCluster = false
                hasSeenVisible = true
            }
        }

        state.entries = built
        state.syncRevision += 1
    }

    @objc public func syncItemStates() {
        guard let tb = backingToolbar else { return }
        let selectedIdent = tb.selectedItemIdentifier

        for entry in state.entries {
            guard let item = entry.toolbarItem else { continue }
            entry.label = item.label
            entry.tooltip = HorosModernControls.toolTip(for: item)
            entry.isEnabled = item.isEnabled
            if entry.kind == .iconButton {
                entry.isActive = (selectedIdent != nil && selectedIdent == item.itemIdentifier)
                entry.icon = HorosModernControls.modernIcon(
                    for: item,
                    pointSize: HorosDesignTokens.toolbarIconSize,
                    useLegacyIcons: state.useLegacyIcons
                )
            } else if entry.kind == .customView, let cv = entry.customView {
                HorosModernControls.refreshDynamicTooltips(inCustomView: cv, forIdentifier: item.itemIdentifier.rawValue)
            }
        }
        state.syncRevision += 1
    }
}

// MARK: - SwiftUI Toolbar Views

private struct HorosSwiftUIToolbarRootView: View {
    let state: HorosSwiftUIToolbarState

    var body: some View {
        let _ = state.syncRevision

        GeometryReader { proxy in
            let layout = computeLayout(availableWidth: proxy.size.width)

            VStack(spacing: 0) {
                if state.topContentInset > 0 {
                    Spacer()
                        .frame(height: state.topContentInset)
                }

                HStack(spacing: 6) {
                    ForEach(layout.visible) { entry in
                        if entry.autoDividerBefore && layout.visible.first?.id != entry.id {
                            ToolbarDivider()
                        }

                        switch entry.kind {
                        case .flexibleSpace:
                            Spacer(minLength: 8)
                        case .space:
                            Spacer().frame(width: 12)
                        case .separator:
                            ToolbarDivider()
                        case .customView:
                            if let customView = entry.customView {
                                ToolbarCustomSlotView(
                                    view: customView,
                                    naturalSize: entry.naturalSize,
                                    label: entry.label,
                                    showsLabel: state.showsLabels,
                                    tooltip: entry.tooltip,
                                    hasOwnControlTooltips: entry.hasOwnControlTooltips
                                )
                            }
                        case .iconButton:
                            ToolbarIconButtonView(
                                entry: entry,
                                showsLabel: state.showsLabels
                            ) {
                                if let item = entry.toolbarItem {
                                    state.invokeItem(item)
                                }
                            }
                        }
                    }

                    if !layout.overflow.isEmpty {
                        Spacer(minLength: 4)
                        ToolbarOverflowMenu(entries: layout.overflow) { item in
                            state.invokeItem(item)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                Divider()
                    .opacity(0.6)
            }
            .background(.bar)
            .contextMenu {
                Button {
                    state.onSetShowsLabels?(true)
                } label: {
                    if state.showsLabels {
                        Label("Icon and Text", systemImage: "checkmark")
                    } else {
                        Text("Icon and Text")
                    }
                }

                Button {
                    state.onSetShowsLabels?(false)
                } label: {
                    if !state.showsLabels {
                        Label("Icon Only", systemImage: "checkmark")
                    } else {
                        Text("Icon Only")
                    }
                }

                Divider()

                Button("Customize Toolbar…") {
                    state.onBeginCustomization?()
                }
            }
        }
        .horosThemed()
    }

    private func computeLayout(availableWidth: CGFloat) -> (visible: [HorosToolbarEntryModel], overflow: [HorosToolbarEntryModel]) {
        let horizontalPadding: CGFloat = 24
        let itemGap: CGFloat = 6
        let dividerWidth: CGFloat = 13
        let overflowButtonReserve: CGFloat = 34

        let entries = state.entries
        guard !entries.isEmpty, availableWidth > 60 else {
            return (entries, [])
        }

        // First compute total fixed width needed if all items are visible
        var totalFixed: CGFloat = horizontalPadding
        for (idx, entry) in entries.enumerated() {
            if entry.autoDividerBefore && idx > 0 {
                totalFixed += dividerWidth + itemGap
            }
            totalFixed += entry.estimatedWidth(showsLabels: state.showsLabels)
            if idx + 1 < entries.count {
                totalFixed += itemGap
            }
        }

        if totalFixed <= availableWidth {
            return (entries, [])
        }

        // Fit greedily from the left, reserving room for the overflow menu
        let budget = max(60, availableWidth - horizontalPadding - overflowButtonReserve)
        var used: CGFloat = 0
        var visible: [HorosToolbarEntryModel] = []
        var overflow: [HorosToolbarEntryModel] = []
        var overflowing = false

        for entry in entries {
            if overflowing {
                if entry.kind == .iconButton {
                    overflow.append(entry)
                }
                continue
            }

            if entry.kind == .flexibleSpace {
                continue
            }

            var needed = entry.estimatedWidth(showsLabels: state.showsLabels)
            if !visible.isEmpty {
                needed += itemGap
                if entry.autoDividerBefore {
                    needed += dividerWidth + itemGap
                }
            }

            if used + needed <= budget || visible.isEmpty {
                visible.append(entry)
                used += needed
            } else {
                overflowing = true
                if entry.kind == .iconButton {
                    overflow.append(entry)
                }
            }
        }

        return (visible, overflow)
    }
}

private struct ToolbarDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1, height: 22)
            .padding(.horizontal, 4)
    }
}

private struct ToolbarIconButtonView: View {
    let entry: HorosToolbarEntryModel
    let showsLabel: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Group {
                    if let nsImage = entry.icon {
                        if nsImage.isTemplate {
                            Image(nsImage: nsImage)
                                .renderingMode(.template)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } else {
                            Image(nsImage: nsImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        }
                    } else {
                        Image(systemName: "square.dashed")
                            .font(.system(size: 16, weight: .regular))
                    }
                }
                .frame(width: 18, height: 18)
                .foregroundStyle(iconForeground)

                if showsLabel && !entry.label.isEmpty {
                    Text(entry.label)
                        .font(.system(size: 10, weight: entry.isActive ? .medium : .regular))
                        .foregroundStyle(labelForeground)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.horizontal, showsLabel ? 7 : 8)
            .padding(.vertical, showsLabel ? 5 : 6)
            .frame(minWidth: showsLabel ? 42 : 32)
            .background(backgroundFill, in: RoundedRectangle(cornerRadius: HorosDesignTokens.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HorosDesignTokens.controlCornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: entry.isActive ? 1 : 0)
            )
            .contentShape(RoundedRectangle(cornerRadius: HorosDesignTokens.controlCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!entry.isEnabled)
        .opacity(entry.isEnabled ? 1.0 : 0.38)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .help(entry.tooltip)
    }

    private var iconForeground: Color {
        if entry.isActive {
            return .accentColor
        }
        return isHovering ? .primary : .primary.opacity(0.85)
    }

    private var labelForeground: Color {
        if entry.isActive {
            return .accentColor
        }
        return isHovering ? .primary : .secondary
    }

    private var backgroundFill: Color {
        if entry.isActive {
            return Color.accentColor.opacity(0.14)
        }
        if isHovering && entry.isEnabled {
            return Color.primary.opacity(0.08)
        }
        return .clear
    }

    private var borderColor: Color {
        entry.isActive ? Color.accentColor.opacity(0.28) : .clear
    }
}

private struct ToolbarCustomSlotView: View {
    let view: NSView
    let naturalSize: CGSize
    let label: String
    let showsLabel: Bool
    let tooltip: String
    let hasOwnControlTooltips: Bool

    var body: some View {
        VStack(spacing: 2) {
            HorosAppKitViewSlot(
                view: view,
                naturalSize: naturalSize,
                fallbackTooltip: hasOwnControlTooltips ? nil : tooltip
            )
            .frame(width: naturalSize.width, height: naturalSize.height)

            if showsLabel && !label.isEmpty {
                Text(label)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: max(naturalSize.width + 12, 80))
                    .help(tooltip)
            }
        }
        .padding(.horizontal, 2)
    }
}

private struct ToolbarOverflowMenu: View {
    let entries: [HorosToolbarEntryModel]
    let onInvoke: (NSToolbarItem) -> Void

    var body: some View {
        Menu {
            ForEach(entries) { entry in
                if let item = entry.toolbarItem {
                    Button {
                        onInvoke(item)
                    } label: {
                        Text(entry.label.isEmpty ? item.itemIdentifier.rawValue : entry.label)
                    }
                    .disabled(!entry.isEnabled)
                }
            }
        } label: {
            Image(systemName: "chevron.right.2")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 26)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More Toolbar Items")
    }
}
