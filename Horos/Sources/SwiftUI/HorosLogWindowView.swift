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

@objc(HorosLogEntryDTO)
public final class HorosLogEntryDTO: NSObject, Identifiable {
    @objc public let entryID: String
    @objc public let startTimeText: String
    @objc public let endTimeText: String
    @objc public let patientName: String
    @objc public let studyName: String
    @objc public let originName: String
    @objc public let destinationName: String
    @objc public let imageSummary: String
    @objc public let message: String
    @objc public let hasError: Bool

    public var id: String { entryID }

    @objc public init(
        entryID: String,
        startTimeText: String,
        endTimeText: String,
        patientName: String,
        studyName: String,
        originName: String,
        destinationName: String,
        imageSummary: String,
        message: String,
        hasError: Bool
    ) {
        self.entryID = entryID
        self.startTimeText = startTimeText
        self.endTimeText = endTimeText
        self.patientName = patientName
        self.studyName = studyName
        self.originName = originName
        self.destinationName = destinationName
        self.imageSummary = imageSummary
        self.message = message
        self.hasError = hasError
        super.init()
    }
}

private enum HorosLogCategory: Int, CaseIterable, Identifiable {
    case receive = 1
    case send = 2
    case move = 3
    case web = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .receive: return "Receive"
        case .send: return "Send"
        case .move: return "Move"
        case .web: return "Web"
        }
    }

    var symbol: String {
        switch self {
        case .receive: return "arrow.down.circle"
        case .send: return "arrow.up.circle"
        case .move: return "arrow.left.arrow.right.circle"
        case .web: return "globe"
        }
    }
}

@Observable
@MainActor
private final class HorosLogWindowState {
    var selectedCategory: HorosLogCategory = .receive
    var entriesByTag: [Int: [HorosLogEntryDTO]] = [:]
    var searchText: String = ""
    var isNetworkLogsActive: Bool = true
    var selection: Set<String> = []

    var onRefresh: (() -> Void)?
    var onExportCSV: ((Int) -> Void)?
    var onActivateNetworkLogs: (() -> Void)?

    var currentEntries: [HorosLogEntryDTO] {
        let raw = entriesByTag[selectedCategory.rawValue] ?? []
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return raw }
        return raw.filter {
            $0.patientName.localizedCaseInsensitiveContains(q) ||
            $0.studyName.localizedCaseInsensitiveContains(q) ||
            $0.originName.localizedCaseInsensitiveContains(q) ||
            $0.destinationName.localizedCaseInsensitiveContains(q) ||
            $0.message.localizedCaseInsensitiveContains(q)
        }
    }
}

@objc(HorosLogWindowBridge)
@MainActor
public final class HorosLogWindowBridge: NSObject {
    @objc public var onRefresh: (() -> Void)?
    @objc public var onExportCSV: ((Int) -> Void)?
    @objc public var onActivateNetworkLogs: (() -> Void)?

    private let state = HorosLogWindowState()
    private let hosting: NSHostingView<HorosLogWindowRootView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosLogWindowRootView(state: state))
        super.init()

        state.onRefresh = { [weak self] in self?.onRefresh?() }
        state.onExportCSV = { [weak self] tag in self?.onExportCSV?(tag) }
        state.onActivateNetworkLogs = { [weak self] in self?.onActivateNetworkLogs?() }
    }

    @objc public func update(
        receive: [HorosLogEntryDTO],
        send: [HorosLogEntryDTO],
        move: [HorosLogEntryDTO],
        web: [HorosLogEntryDTO],
        networkLogsActive: Bool
    ) {
        state.entriesByTag[1] = receive
        state.entriesByTag[2] = send
        state.entriesByTag[3] = move
        state.entriesByTag[4] = web
        state.isNetworkLogsActive = networkLogsActive
    }
}

// MARK: - SwiftUI Network Logs View

private struct HorosLogWindowRootView: View {
    @Bindable var state: HorosLogWindowState

    var body: some View {
        VStack(spacing: 0) {
            if !state.isNetworkLogsActive {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Network Logs are currently disabled in Preferences.")
                        .font(.subheadline)
                    Spacer()
                    Button("Activate Now") {
                        state.onActivateNetworkLogs?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.orange.opacity(0.12))
                Divider()
            }

            topBar
            Divider()
            contentArea
            Divider()
            footerBar
        }
        .frame(minWidth: 740, minHeight: 420)
        .horosThemed()
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Picker("Log Type", selection: $state.selectedCategory) {
                ForEach(HorosLogCategory.allCases) { cat in
                    Text("\(cat.title) (\((state.entriesByTag[cat.rawValue] ?? []).count))")
                        .tag(cat)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420)

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search logs…", text: $state.searchText)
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
            .frame(width: 220)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private var contentArea: some View {
        if state.currentEntries.isEmpty {
            ContentUnavailableView(
                "No \(state.selectedCategory.title) Log Entries",
                systemImage: state.selectedCategory.symbol,
                description: Text(state.searchText.isEmpty
                    ? "DICOM network \(state.selectedCategory.title.lowercased()) activity will appear here."
                    : "No entries match \"\(state.searchText)\".")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Table(state.currentEntries, selection: $state.selection) {
                TableColumn("Start Time") { row in
                    Text(row.startTimeText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 115, ideal: 135)

                TableColumn("Patient", value: \.patientName)
                    .width(min: 110, ideal: 150)

                TableColumn("Study", value: \.studyName)
                    .width(min: 120, ideal: 165)

                TableColumn("Origin", value: \.originName)
                    .width(min: 80, ideal: 110)

                TableColumn("Destination", value: \.destinationName)
                    .width(min: 80, ideal: 110)

                TableColumn("Images") { row in
                    Text(row.imageSummary)
                        .font(.caption.monospacedDigit())
                }
                .width(min: 62, ideal: 76)

                TableColumn("Status / Message") { row in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(row.hasError ? Color.red : Color.green)
                            .frame(width: 6, height: 6)
                        Text(row.message)
                            .lineLimit(1)
                    }
                }
                .width(min: 120, ideal: 180)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
        }
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            HorosStatusBar(
                text: "\(state.currentEntries.count) \(state.selectedCategory.title.lowercased()) log record(s)",
                symbolName: "clock.arrow.circlepath"
            )
            Spacer()
            Button {
                state.onRefresh?()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }

            Button {
                state.onExportCSV?(state.selectedCategory.rawValue)
            } label: {
                Label("Export CSV…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .disabled(state.currentEntries.isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
    }
}
