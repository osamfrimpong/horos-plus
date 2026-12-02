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

@objc(HorosSendDestinationDTO)
public final class HorosSendDestinationDTO: NSObject, Identifiable {
    @objc public let index: Int
    @objc public let name: String
    @objc public let aeTitle: String
    @objc public let addressAndPort: String

    public var id: Int { index }

    @objc public init(index: Int, name: String, aeTitle: String, addressAndPort: String) {
        self.index = index
        self.name = name
        self.aeTitle = aeTitle
        self.addressAndPort = addressAndPort
        super.init()
    }
}

private struct HorosTransferSyntaxOption: Identifiable, Hashable {
    let id: Int
    let title: String
}

@Observable
@MainActor
private final class HorosSendSheetState {
    var destinations: [HorosSendDestinationDTO] = []
    var selectedServerIndex: Int = 0
    var fileCountText: String = "0"
    var keyImageMode: Int = 0 // 0 = All, 1 = Key Images, 2 = Secondary Captures
    var hasKeyImages: Bool = false
    var hasSecondaryCaptures: Bool = false
    var transferSyntax: Int = 0
    var sendROIs: Bool = true
    var concurrentThreads: Int = 1

    let syntaxes: [HorosTransferSyntaxOption] = [
        HorosTransferSyntaxOption(id: 0,  title: "Explicit VR Little Endian"),
        HorosTransferSyntaxOption(id: 9,  title: "Implicit VR Little Endian"),
        HorosTransferSyntaxOption(id: 11, title: "Explicit VR Big Endian"),
        HorosTransferSyntaxOption(id: 1,  title: "JPEG 2000 Lossless"),
        HorosTransferSyntaxOption(id: 2,  title: "JPEG 2000 Lossy (10:1)"),
        HorosTransferSyntaxOption(id: 3,  title: "JPEG 2000 Lossy (20:1)"),
        HorosTransferSyntaxOption(id: 4,  title: "JPEG 2000 Lossy (50:1)"),
        HorosTransferSyntaxOption(id: 5,  title: "JPEG Lossless"),
        HorosTransferSyntaxOption(id: 6,  title: "JPEG Lossy (High)"),
        HorosTransferSyntaxOption(id: 7,  title: "JPEG Lossy (Medium)"),
        HorosTransferSyntaxOption(id: 8,  title: "JPEG Lossy (Low)"),
        HorosTransferSyntaxOption(id: 13, title: "JPEG-LS Lossless"),
        HorosTransferSyntaxOption(id: 14, title: "JPEG-LS Lossy (10:1)"),
        HorosTransferSyntaxOption(id: 15, title: "JPEG-LS Lossy (20:1)"),
        HorosTransferSyntaxOption(id: 16, title: "JPEG-LS Lossy (50:1)"),
        HorosTransferSyntaxOption(id: 10, title: "RLE Lossless")
    ]

    var onSelectServer: ((Int) -> Void)?
    var onSelectKeyImageMode: ((Int) -> Void)?
    var onSelectTransferSyntax: ((Int) -> Void)?
    var onToggleSendROIs: ((Bool) -> Void)?
    var onChangeThreads: ((Int) -> Void)?
    var onConfirmSend: (() -> Void)?
    var onCancel: (() -> Void)?

    var selectedDestination: HorosSendDestinationDTO? {
        destinations.first { $0.index == selectedServerIndex } ?? destinations.first
    }
}

@objc(HorosSendSheetBridge)
@MainActor
public final class HorosSendSheetBridge: NSObject {
    @objc public var onSelectServer: ((Int) -> Void)?
    @objc public var onSelectKeyImageMode: ((Int) -> Void)?
    @objc public var onSelectTransferSyntax: ((Int) -> Void)?
    @objc public var onToggleSendROIs: ((Bool) -> Void)?
    @objc public var onChangeThreads: ((Int) -> Void)?
    @objc public var onConfirmSend: (() -> Void)?
    @objc public var onCancel: (() -> Void)?

    private let state = HorosSendSheetState()
    private let hosting: NSHostingView<HorosSendSheetView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosSendSheetView(state: state))
        super.init()

        state.onSelectServer = { [weak self] idx in self?.onSelectServer?(idx) }
        state.onSelectKeyImageMode = { [weak self] mode in self?.onSelectKeyImageMode?(mode) }
        state.onSelectTransferSyntax = { [weak self] ts in self?.onSelectTransferSyntax?(ts) }
        state.onToggleSendROIs = { [weak self] enabled in self?.onToggleSendROIs?(enabled) }
        state.onChangeThreads = { [weak self] threads in self?.onChangeThreads?(threads) }
        state.onConfirmSend = { [weak self] in self?.onConfirmSend?() }
        state.onCancel = { [weak self] in self?.onCancel?() }
    }

    @objc public func update(
        destinations: [HorosSendDestinationDTO],
        selectedServerIndex: Int,
        fileCountText: String,
        keyImageMode: Int,
        hasKeyImages: Bool,
        hasSecondaryCaptures: Bool,
        transferSyntax: Int,
        sendROIs: Bool,
        concurrentThreads: Int
    ) {
        state.destinations = destinations
        state.selectedServerIndex = selectedServerIndex
        state.fileCountText = fileCountText
        state.keyImageMode = keyImageMode
        state.hasKeyImages = hasKeyImages
        state.hasSecondaryCaptures = hasSecondaryCaptures
        state.transferSyntax = transferSyntax
        state.sendROIs = sendROIs
        state.concurrentThreads = max(1, min(8, concurrentThreads))
    }
}

// MARK: - SwiftUI DICOM Send Sheet View

private struct HorosSendSheetView: View {
    @Bindable var state: HorosSendSheetState

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "paperplane.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Send DICOM Studies")
                        .font(.headline)
                    Text("Transmit selected images via DICOM C-STORE")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HorosBadge("\(state.fileCountText) files")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            Form {
                Section("Destination PACS Node") {
                    Picker("Server", selection: $state.selectedServerIndex) {
                        ForEach(state.destinations) { dest in
                            Text(dest.name).tag(dest.index)
                        }
                    }
                    .onChange(of: state.selectedServerIndex) { _, newValue in
                        state.onSelectServer?(newValue)
                    }

                    if let dest = state.selectedDestination {
                        LabeledContent("Endpoint") {
                            HStack(spacing: 8) {
                                if !dest.aeTitle.isEmpty {
                                    HorosBadge(dest.aeTitle, tint: .teal)
                                }
                                Text(dest.addressAndPort)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Selection & Transfer Options") {
                    Picker("Images", selection: $state.keyImageMode) {
                        Text("All Selected").tag(0)
                        Text("Key Images Only").tag(1)
                        Text("Secondary Captures").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: state.keyImageMode) { _, newValue in
                        state.onSelectKeyImageMode?(newValue)
                    }

                    Picker("Transfer Syntax", selection: $state.transferSyntax) {
                        ForEach(state.syntaxes) { syn in
                            Text(syn.title).tag(syn.id)
                        }
                    }
                    .onChange(of: state.transferSyntax) { _, newValue in
                        state.onSelectTransferSyntax?(newValue)
                    }

                    Toggle("Include Horos ROIs, Annotations & Reports", isOn: $state.sendROIs)
                        .onChange(of: state.sendROIs) { _, newValue in
                            state.onToggleSendROIs?(newValue)
                        }

                    Stepper("Concurrent Connections: \(state.concurrentThreads)", value: $state.concurrentThreads, in: 1...8)
                        .onChange(of: state.concurrentThreads) { _, newValue in
                            state.onChangeThreads?(newValue)
                        }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    state.onCancel?()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    state.onConfirmSend?()
                } label: {
                    Label("Send", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(state.destinations.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .frame(width: 500, height: 420)
        .horosThemed()
    }
}
