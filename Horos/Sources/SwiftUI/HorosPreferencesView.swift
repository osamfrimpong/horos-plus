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

// MARK: - Objective-C DTO & Bridge

@objc(HorosPreferencePaneItemDTO)
public final class HorosPreferencePaneItemDTO: NSObject, Identifiable {
    @objc public let resourceName: String
    @objc public let title: String
    @objc public let groupName: String
    @objc public let sfSymbolName: String
    @objc public let tintName: String
    @objc public let fallbackImage: NSImage?

    public var id: String { resourceName }

    @objc public init(
        resourceName: String,
        title: String,
        groupName: String,
        sfSymbolName: String,
        tintName: String,
        fallbackImage: NSImage?
    ) {
        self.resourceName = resourceName
        self.title = title
        self.groupName = groupName
        self.sfSymbolName = sfSymbolName
        self.tintName = tintName
        self.fallbackImage = fallbackImage
        super.init()
    }
}

@Observable
@MainActor
private final class HorosPreferencesState {
    var items: [HorosPreferencePaneItemDTO] = []
    var selectedResourceName: String?
    var activeTitle: String = "Preferences"
    var activeGroup: String = ""
    var activeSymbolName: String = "gearshape"
    var activeTintName: String = "gray"
    var activePaneView: NSView?
    var activePaneSize: CGSize = CGSize(width: 660, height: 480)
    var paneRevision: Int = 0

    var searchText: String = ""
    var requiresAuth: Bool = false
    var isUnlocked: Bool = true

    var onSelectPane: ((String) -> Void)?
    var onToggleAuth: (() -> Void)?

    var groupOrder: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in filteredItems {
            if !seen.contains(item.groupName) {
                seen.insert(item.groupName)
                result.append(item.groupName)
            }
        }
        return result
    }

    var filteredItems: [HorosPreferencePaneItemDTO] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.groupName.localizedCaseInsensitiveContains(q)
        }
    }

    func items(in group: String) -> [HorosPreferencePaneItemDTO] {
        filteredItems.filter { $0.groupName == group }
    }
}

@objc(HorosPreferencesBridge)
@MainActor
public final class HorosPreferencesBridge: NSObject {
    @objc public var onSelectPane: ((String) -> Void)?
    @objc public var onToggleAuth: (() -> Void)?

    private let state = HorosPreferencesState()
    private let hosting: NSHostingView<HorosPreferencesRootView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosPreferencesRootView(state: state))
        super.init()

        state.onSelectPane = { [weak self] resourceName in
            self?.onSelectPane?(resourceName)
        }
        state.onToggleAuth = { [weak self] in
            self?.onToggleAuth?()
        }
    }

    @objc public func setPanes(_ items: [HorosPreferencePaneItemDTO]) {
        state.items = items
    }

    @objc public func displayPane(
        resourceName: String,
        title: String,
        groupName: String,
        sfSymbolName: String,
        tintName: String,
        contentView: NSView?,
        preferredSize: NSSize
    ) {
        if state.selectedResourceName != resourceName {
            state.selectedResourceName = resourceName
        }
        state.activeTitle = title
        state.activeGroup = groupName
        state.activeSymbolName = sfSymbolName
        state.activeTintName = tintName
        state.activePaneView = contentView
        state.activePaneSize = CGSize(
            width: max(540, preferredSize.width),
            height: max(320, preferredSize.height)
        )
        state.paneRevision += 1
    }

    @objc public func clearActivePane() {
        state.activePaneView = nil
        state.paneRevision += 1
    }

    @objc public func setAuthorizationState(requiresAuth: Bool, unlocked: Bool) {
        state.requiresAuth = requiresAuth
        state.isUnlocked = unlocked
    }

    @objc public func selectNextPane(delta: Int) {
        guard !state.items.isEmpty else { return }
        let currentIndex = state.items.firstIndex { $0.resourceName == state.selectedResourceName } ?? -1
        var nextIndex = currentIndex + delta
        if nextIndex < 0 { nextIndex = state.items.count - 1 }
        if nextIndex >= state.items.count { nextIndex = 0 }
        let next = state.items[nextIndex]
        state.selectedResourceName = next.resourceName
        state.onSelectPane?(next.resourceName)
    }
}

// MARK: - SwiftUI Preferences Views

private func horosPrefColor(for name: String) -> Color {
    switch name {
    case "blue": return .blue
    case "indigo": return .indigo
    case "purple": return .purple
    case "pink": return .pink
    case "orange": return .orange
    case "teal": return .teal
    case "green": return .green
    case "cyan": return .cyan
    case "red": return .red
    default: return .gray
    }
}

private struct HorosPreferencesRootView: View {
    @Bindable var state: HorosPreferencesState

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 205, ideal: 228, max: 268)
        } detail: {
            detailPane
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 820, minHeight: 540)
        .horosThemed()
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            // Search field
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search Settings…", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                if !state.searchText.isEmpty {
                    Button {
                        state.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            List(selection: $state.selectedResourceName) {
                ForEach(state.groupOrder, id: \.self) { group in
                    Section(group) {
                        ForEach(state.items(in: group)) { item in
                            HStack(spacing: 9) {
                                preferenceIconBadge(
                                    symbol: item.sfSymbolName,
                                    tint: horosPrefColor(for: item.tintName),
                                    fallback: item.fallbackImage
                                )
                                Text(item.title)
                                    .font(.subheadline)
                                    .lineLimit(1)
                            }
                            .tag(item.resourceName)
                            .padding(.vertical, 1)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .onChange(of: state.selectedResourceName) { _, newValue in
                if let resourceName = newValue {
                    state.onSelectPane?(resourceName)
                }
            }

            if state.requiresAuth {
                Divider()
                HStack(spacing: 8) {
                    Button {
                        state.onToggleAuth?()
                    } label: {
                        Label(
                            state.isUnlocked ? "Unlocked — Click to Lock" : "Locked — Click to Unlock",
                            systemImage: state.isUnlocked ? "lock.open.fill" : "lock.fill"
                        )
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(state.isUnlocked ? Color.secondary : Color.orange)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.bar)
            }
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        let _ = state.paneRevision

        VStack(spacing: 0) {
            // Native macOS Settings detail header
            HStack(spacing: 10) {
                preferenceIconBadge(
                    symbol: state.activeSymbolName,
                    tint: horosPrefColor(for: state.activeTintName),
                    fallback: nil
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.activeTitle)
                        .font(.title3.weight(.semibold))
                    if !state.activeGroup.isEmpty {
                        Text(state.activeGroup)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            if let paneView = state.activePaneView {
                ScrollView([.vertical, .horizontal]) {
                    HorosPreferencePaneHost(
                        paneView: paneView,
                        preferredSize: state.activePaneSize,
                        revision: state.paneRevision
                    )
                    .frame(
                        minWidth: state.activePaneSize.width,
                        minHeight: state.activePaneSize.height,
                        alignment: .topLeading
                    )
                    .padding(18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "Select a Setting",
                    systemImage: "gearshape.2",
                    description: Text("Choose a preference pane from the sidebar to configure Horos.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func preferenceIconBadge(symbol: String, tint: Color, fallback: NSImage?) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.gradient)
                .frame(width: 22, height: 22)

            if !symbol.isEmpty {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
            } else if let fallback {
                Image(nsImage: fallback)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 15, height: 15)
            }
        }
    }
}

/// Hosts an `NSPreferencePane`'s `.mainView` safely inside SwiftUI's ScrollView.
private struct HorosPreferencePaneHost: NSViewRepresentable {
    final class FlippedContainer: NSView {
        weak var hostedView: NSView?

        override var isFlipped: Bool { true }

        func mount(_ view: NSView, preferredSize: CGSize) {
            if hostedView !== view {
                if let existing = hostedView, existing.superview === self {
                    existing.removeFromSuperview()
                }
                hostedView = view
                if view.superview !== self {
                    view.removeFromSuperview()
                    view.translatesAutoresizingMaskIntoConstraints = true
                    view.autoresizingMask = []
                    addSubview(view)
                }
            }
            let size = CGSize(
                width: max(view.frame.width, preferredSize.width),
                height: max(view.frame.height, preferredSize.height)
            )
            view.frame = NSRect(origin: .zero, size: size)
        }
    }

    let paneView: NSView
    let preferredSize: CGSize
    let revision: Int

    func makeNSView(context: Context) -> FlippedContainer {
        let container = FlippedContainer(frame: NSRect(origin: .zero, size: preferredSize))
        container.mount(paneView, preferredSize: preferredSize)
        return container
    }

    func updateNSView(_ nsView: FlippedContainer, context: Context) {
        nsView.mount(paneView, preferredSize: preferredSize)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: FlippedContainer, context: Context) -> CGSize? {
        preferredSize
    }
}
