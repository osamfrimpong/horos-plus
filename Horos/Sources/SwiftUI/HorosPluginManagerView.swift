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

@objc(HorosPluginItemDTO)
public final class HorosPluginItemDTO: NSObject, Identifiable {
    @objc public let name: String
    @objc public let version: String
    @objc public let availability: String
    @objc public let isActive: Bool

    public var id: String { name }

    @objc public init(name: String, version: String, availability: String, isActive: Bool) {
        self.name = name
        self.version = version
        self.availability = availability
        self.isActive = isActive
        super.init()
    }
}

@Observable
@MainActor
private final class HorosPluginManagerState {
    var plugins: [HorosPluginItemDTO] = []
    var availabilities: [String] = []
    var selectedPluginName: String?
    var searchText: String = ""

    var onToggleActivation: ((String, Bool) -> Void)?
    var onChangeAvailability: ((String, String) -> Void)?
    var onDeletePlugin: ((String) -> Void)?
    var onReloadPlugins: (() -> Void)?
    var onOpenPluginsFolder: (() -> Void)?

    var filteredPlugins: [HorosPluginItemDTO] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return plugins }
        return plugins.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.version.localizedCaseInsensitiveContains(q) ||
            $0.availability.localizedCaseInsensitiveContains(q)
        }
    }

    var selectedPlugin: HorosPluginItemDTO? {
        guard let name = selectedPluginName else { return nil }
        return plugins.first { $0.name == name }
    }
}

@objc(HorosPluginManagerBridge)
@MainActor
public final class HorosPluginManagerBridge: NSObject {
    @objc public var onToggleActivation: ((String, Bool) -> Void)?
    @objc public var onChangeAvailability: ((String, String) -> Void)?
    @objc public var onDeletePlugin: ((String) -> Void)?
    @objc public var onReloadPlugins: (() -> Void)?
    @objc public var onOpenPluginsFolder: (() -> Void)?

    private let state = HorosPluginManagerState()
    private let hosting: NSHostingView<HorosPluginManagerView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosPluginManagerView(state: state))
        super.init()

        state.onToggleActivation = { [weak self] name, active in
            self?.onToggleActivation?(name, active)
        }
        state.onChangeAvailability = { [weak self] name, avail in
            self?.onChangeAvailability?(name, avail)
        }
        state.onDeletePlugin = { [weak self] name in
            self?.onDeletePlugin?(name)
        }
        state.onReloadPlugins = { [weak self] in
            self?.onReloadPlugins?()
        }
        state.onOpenPluginsFolder = { [weak self] in
            self?.onOpenPluginsFolder?()
        }
    }

    @objc public func update(plugins: [HorosPluginItemDTO], availabilities: [String]) {
        state.plugins = plugins
        state.availabilities = availabilities
        if let sel = state.selectedPluginName, !plugins.contains(where: { $0.name == sel }) {
            state.selectedPluginName = nil
        }
    }
}

// MARK: - SwiftUI Plugin Manager View

private struct HorosPluginManagerView: View {
    @Bindable var state: HorosPluginManagerState

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            contentArea
            Divider()
            footerBar
        }
        .frame(minWidth: 640, minHeight: 420)
        .horosThemed()
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.title2)
                .foregroundStyle(.purple)

            VStack(alignment: .leading, spacing: 1) {
                Text("Installed Plugins")
                    .font(.headline)
                Text("Manage Horos & OsiriX plugin extensions")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search plugins…", text: $state.searchText)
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
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .frame(width: 210)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private var contentArea: some View {
        if state.filteredPlugins.isEmpty {
            ContentUnavailableView(
                state.plugins.isEmpty ? "No Plugins Installed" : "No Matching Plugins",
                systemImage: "puzzlepiece.extension",
                description: Text(state.plugins.isEmpty
                    ? "Install .horosplugin or .osirixplugin bundles into the Horos Plugins folder."
                    : "No plugins match \"\(state.searchText)\".")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Table(state.filteredPlugins, selection: $state.selectedPluginName) {
                TableColumn("Enabled") { plugin in
                    Toggle("", isOn: Binding(
                        get: { plugin.isActive },
                        set: { newValue in
                            state.onToggleActivation?(plugin.name, newValue)
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }
                .width(min: 52, ideal: 60, max: 68)

                TableColumn("Plugin") { plugin in
                    Text(plugin.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(plugin.isActive ? .primary : .secondary)
                }
                .width(min: 160, ideal: 240)

                TableColumn("Version") { plugin in
                    Text(plugin.version.isEmpty ? "—" : plugin.version)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 70, ideal: 95)

                TableColumn("Availability") { plugin in
                    if state.availabilities.count > 1 {
                        Picker("", selection: Binding(
                            get: { plugin.availability },
                            set: { newAvail in
                                state.onChangeAvailability?(plugin.name, newAvail)
                            }
                        )) {
                            ForEach(state.availabilities, id: \.self) { avail in
                                Text(avail).tag(avail)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                    } else {
                        Text(plugin.availability)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .width(min: 130, ideal: 170)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            HorosStatusBar(
                text: "\(state.plugins.filter(\.isActive).count) active of \(state.plugins.count) installed",
                symbolName: "puzzlepiece"
            )

            Spacer()

            Button {
                state.onOpenPluginsFolder?()
            } label: {
                Label("Plugins Folder", systemImage: "folder")
            }

            Button(role: .destructive) {
                if let name = state.selectedPluginName {
                    state.onDeletePlugin?(name)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(state.selectedPlugin == nil)

            Button {
                state.onReloadPlugins?()
            } label: {
                Label("Reload Plugins", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
    }
}
