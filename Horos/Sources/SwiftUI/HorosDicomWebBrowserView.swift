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

// MARK: - Objective-C DTOs & Bridge

@objc(HorosDicomWebStudyDTO)
public final class HorosDicomWebStudyDTO: NSObject, Identifiable {
    @objc public let rowIndex: Int
    @objc public let patientName: String
    @objc public let patientID: String
    @objc public let studyDate: String
    @objc public let modalities: String
    @objc public let studyDescription: String
    @objc public let seriesCount: Int
    @objc public let instanceCount: Int

    public var id: Int { rowIndex }

    @objc public init(
        rowIndex: Int,
        patientName: String,
        patientID: String,
        studyDate: String,
        modalities: String,
        studyDescription: String,
        seriesCount: Int,
        instanceCount: Int
    ) {
        self.rowIndex = rowIndex
        self.patientName = patientName
        self.patientID = patientID
        self.studyDate = studyDate
        self.modalities = modalities
        self.studyDescription = studyDescription
        self.seriesCount = seriesCount
        self.instanceCount = instanceCount
        super.init()
    }
}

@objc(HorosDicomWebSeriesDTO)
public final class HorosDicomWebSeriesDTO: NSObject, Identifiable {
    @objc public let rowIndex: Int
    @objc public let seriesNumber: Int
    @objc public let modality: String
    @objc public let seriesDescription: String
    @objc public let instanceCount: Int
    @objc public let seriesInstanceUID: String

    public var id: Int { rowIndex }

    @objc public init(
        rowIndex: Int,
        seriesNumber: Int,
        modality: String,
        seriesDescription: String,
        instanceCount: Int,
        seriesInstanceUID: String
    ) {
        self.rowIndex = rowIndex
        self.seriesNumber = seriesNumber
        self.modality = modality
        self.seriesDescription = seriesDescription
        self.instanceCount = instanceCount
        self.seriesInstanceUID = seriesInstanceUID
        super.init()
    }
}

@Observable
@MainActor
private final class HorosDicomWebState {
    var baseURL: String = ""
    var username: String = ""
    var password: String = ""

    var searchPatientName: String = ""
    var searchPatientID: String = ""
    var selectedModality: String = "All"

    var studies: [HorosDicomWebStudyDTO] = []
    var series: [HorosDicomWebSeriesDTO] = []

    var selectedStudyID: Int?
    var selectedSeriesID: Int?

    var statusMessage: String = "Configure a DICOMweb endpoint (e.g. Orthanc) and click Query."
    var isBusy: Bool = false
    var isUploading: Bool = false
    var isRetrieving: Bool = false

    let modalities = ["All", "CT", "MR", "DX", "CR", "US", "PT", "MG"]

    var onTestConnection: ((String, String, String) -> Void)?
    var onQueryStudies: ((String, String, String, String, String, String) -> Void)?
    var onSelectStudy: ((Int) -> Void)?
    var onRetrieveSeries: ((Int, String, String, String) -> Void)?
    var onUploadLocalStudy: ((String, String, String) -> Void)?
}

@objc(HorosDicomWebBrowserBridge)
@MainActor
public final class HorosDicomWebBrowserBridge: NSObject {
    @objc public var onTestConnection: ((String, String, String) -> Void)?
    @objc public var onQueryStudies: ((String, String, String, String, String, String) -> Void)?
    @objc public var onSelectStudy: ((Int) -> Void)?
    @objc public var onRetrieveSeries: ((Int, String, String, String) -> Void)?
    @objc public var onUploadLocalStudy: ((String, String, String) -> Void)?

    private let state = HorosDicomWebState()
    private let hosting: NSHostingView<HorosDicomWebBrowserView>

    @objc public var view: NSView { hosting }

    @objc public init(baseURL: String, username: String, password: String) {
        self.hosting = NSHostingView(rootView: HorosDicomWebBrowserView(state: state))
        super.init()

        state.baseURL = baseURL
        state.username = username
        state.password = password

        state.onTestConnection = { [weak self] url, user, pass in
            self?.onTestConnection?(url, user, pass)
        }
        state.onQueryStudies = { [weak self] url, user, pass, name, pid, mod in
            self?.onQueryStudies?(url, user, pass, name, pid, mod)
        }
        state.onSelectStudy = { [weak self] idx in
            self?.onSelectStudy?(idx)
        }
        state.onRetrieveSeries = { [weak self] idx, url, user, pass in
            self?.onRetrieveSeries?(idx, url, user, pass)
        }
        state.onUploadLocalStudy = { [weak self] url, user, pass in
            self?.onUploadLocalStudy?(url, user, pass)
        }
    }

    @objc public func setStatus(_ text: String, busy: Bool) {
        state.statusMessage = text
        state.isBusy = busy
    }

    @objc public func setStudies(_ studies: [HorosDicomWebStudyDTO]) {
        state.studies = studies
        state.selectedStudyID = nil
        state.series = []
        state.selectedSeriesID = nil
    }

    @objc public func setSeries(_ series: [HorosDicomWebSeriesDTO]) {
        state.series = series
        state.selectedSeriesID = series.first?.rowIndex
    }

    @objc public func setUploading(_ uploading: Bool) {
        state.isUploading = uploading
        state.isBusy = uploading || state.isRetrieving
    }

    @objc public func setRetrieving(_ retrieving: Bool) {
        state.isRetrieving = retrieving
        state.isBusy = retrieving || state.isUploading
    }
}

// MARK: - SwiftUI DICOMweb Browser View

private struct HorosDicomWebBrowserView: View {
    @Bindable var state: HorosDicomWebState

    var body: some View {
        VStack(spacing: 0) {
            connectionAndFilterHeader
            Divider()
            VSplitView {
                studiesSection
                    .frame(minHeight: 170)
                seriesSection
                    .frame(minHeight: 140)
            }
            Divider()
            footerBar
        }
        .frame(minWidth: 720, minHeight: 480)
        .horosThemed()
    }

    private var connectionAndFilterHeader: some View {
        VStack(spacing: 10) {
            // Connection row
            HStack(spacing: 8) {
                Label("Endpoint", systemImage: "server.rack")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                TextField("http://127.0.0.1:8042/dicom-web", text: $state.baseURL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(triggerQuery)

                TextField("Username", text: $state.username)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)

                SecureField("Password", text: $state.password)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)

                Button("Test") {
                    state.onTestConnection?(state.baseURL, state.username, state.password)
                }

                Button {
                    triggerQuery()
                } label: {
                    Label("Query", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
            }

            // QIDO-RS filter row
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Text("Patient Name")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Any", text: $state.searchPatientName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                        .onSubmit(triggerQuery)
                }

                HStack(spacing: 6) {
                    Text("Patient ID")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Any", text: $state.searchPatientID)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 160)
                        .onSubmit(triggerQuery)
                }

                Picker("Modality", selection: $state.selectedModality) {
                    ForEach(state.modalities, id: \.self) { mod in
                        Text(mod).tag(mod)
                    }
                }
                .frame(width: 150)

                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var studiesSection: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Studies (QIDO-RS)", systemImage: "folder")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !state.studies.isEmpty {
                    HorosBadge("\(state.studies.count)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.35))

            if state.studies.isEmpty {
                ContentUnavailableView(
                    "No Studies Loaded",
                    systemImage: "network",
                    description: Text("Enter a DICOMweb server URL and click Query to search remote studies.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(state.studies, selection: $state.selectedStudyID) {
                    TableColumn("Patient Name", value: \.patientName)
                        .width(min: 140, ideal: 190)
                    TableColumn("Patient ID", value: \.patientID)
                        .width(min: 90, ideal: 115)
                    TableColumn("Date") { s in
                        Text(s.studyDate)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 76, ideal: 90)
                    TableColumn("Modality") { s in
                        if !s.modalities.isEmpty {
                            HorosBadge(s.modalities, tint: horosModalityTint(s.modalities.components(separatedBy: ",").first ?? ""))
                        }
                    }
                    .width(min: 66, ideal: 80)
                    TableColumn("Study Description", value: \.studyDescription)
                        .width(min: 160, ideal: 240)
                    TableColumn("Series / Imgs") { s in
                        Text("\(s.seriesCount) / \(s.instanceCount)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 80, ideal: 90)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .onChange(of: state.selectedStudyID) { _, newValue in
                    state.onSelectStudy?(newValue ?? -1)
                }
            }
        }
    }

    private var seriesSection: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Series", systemImage: "square.stack.3d.up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !state.series.isEmpty {
                    HorosBadge("\(state.series.count)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.35))

            if state.series.isEmpty {
                ContentUnavailableView(
                    state.selectedStudyID == nil ? "Select a Study" : "No Series Found",
                    systemImage: "square.stack.3d.up",
                    description: Text(state.selectedStudyID == nil
                        ? "Choose a study above to browse its DICOM series."
                        : "The selected study returned no series.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(state.series, selection: $state.selectedSeriesID) {
                    TableColumn("#") { ser in
                        Text("\(ser.seriesNumber)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 36, ideal: 46, max: 60)
                    TableColumn("Modality") { ser in
                        HorosBadge(ser.modality, tint: horosModalityTint(ser.modality))
                    }
                    .width(min: 66, ideal: 78)
                    TableColumn("Series Description", value: \.seriesDescription)
                        .width(min: 200, ideal: 340)
                    TableColumn("Instances") { ser in
                        Text("\(ser.instanceCount)")
                            .monospacedDigit()
                    }
                    .width(min: 70, ideal: 84)
                    TableColumn("Series UID") { ser in
                        Text(ser.seriesInstanceUID)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .width(min: 140, ideal: 200)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            HorosStatusBar(text: state.statusMessage, isBusy: state.isBusy, symbolName: "info.circle")
            Spacer()

            Button {
                state.onUploadLocalStudy?(state.baseURL, state.username, state.password)
            } label: {
                Label("Send Local (STOW-RS)", systemImage: "arrow.up.doc")
            }
            .disabled(state.isUploading)

            Button {
                let idx = state.selectedSeriesID ?? state.series.first?.rowIndex ?? -1
                if idx >= 0 {
                    state.onRetrieveSeries?(idx, state.baseURL, state.username, state.password)
                }
            } label: {
                Label("Retrieve (WADO-RS)", systemImage: "arrow.down.doc")
            }
            .buttonStyle(.borderedProminent)
            .disabled(state.series.isEmpty || state.isRetrieving)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func triggerQuery() {
        state.onQueryStudies?(
            state.baseURL,
            state.username,
            state.password,
            state.searchPatientName,
            state.searchPatientID,
            state.selectedModality
        )
    }
}
