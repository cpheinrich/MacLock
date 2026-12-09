import AppKit
import MacLockCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var coordinator: LockCoordinator
    @ObservedObject var appBlockCoordinator: AppBlockCoordinator
    @ObservedObject var torCoordinator: TorLockCoordinator
    let features: FeatureConfiguration
    @ObservedObject var deviceStore: RemoteDeviceStore
    @ObservedObject var scheduleStore: RemoteScheduleStore

    @State private var showingDevices = false
    @State private var lockMode = 0
    @State private var showingAppConfirmation = false
    @State private var pendingAppDuration: TimeInterval?
    @State private var pendingAppStart: Date?
    @State private var lockThisMac = true
    @State private var macDeviceIDs: Set<UUID> = []
    @State private var blockTorHere = true
    @State private var torDeviceIDs: Set<UUID> = []
    @State private var knownDeviceIDs: Set<UUID> = []
    @State private var isSubmitting = false
    @AppStorage("lastMultiMacResult") private var lastMultiMacResult = ""

    @State private var macHoursText = "0"
    @State private var macMinutesText = "15"
    @State private var macDelayHoursText = "0"
    @State private var macDelayMinutesText = "45"
    @State private var editingMacSchedule = false
    @State private var editingRemoteID: UUID?
    @State private var initialMacDelayHoursText = ""
    @State private var initialMacDelayMinutesText = ""
    @State private var torDaysText = "0"
    @State private var torHoursText = "0"
    @State private var torMinutesText = "15"
    @State private var showingMacConfirmation = false
    @State private var showingMacScheduleConfirmation = false
    @State private var showingTorConfirmation = false
    @State private var pendingMacSelectionDate: Date?
    @State private var pendingMacDeadline: Date?
    @State private var pendingMacDuration: TimeInterval?
    @State private var pendingMacStart: Date?
    @State private var pendingTorSelectionDate: Date?
    @State private var pendingTorDeadline: Date?
    @State private var pendingTorDuration: TimeInterval?
    @State private var startError: String?

    private let macPresets = [15, 30, 60, 120, 240, 480, 720]
    private let torPresets: [(String, TimeInterval)] = [
        ("15m", 15 * 60),
        ("1h", 60 * 60),
        ("1d", 24 * 60 * 60),
        ("7d", 7 * 24 * 60 * 60),
        ("30d", 30 * 24 * 60 * 60),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                #if !APP_STORE
                Picker("Block", selection: $lockMode) {
                    Text("Entire Mac").tag(0)
                    Text("Selected apps").tag(1)
                }
                .pickerStyle(.segmented)
                .onAppear {
                    if appBlockCoordinator.isActive { lockMode = 1 }
                }
                .onChange(of: appBlockCoordinator.isActive) { _, active in
                    if active { lockMode = 1 }
                }
                #endif
                #if APP_STORE
                macSection
                #else
                if lockMode == 0 { macSection } else { appSection }
                #endif
                if !scheduleStore.active().isEmpty {
                    remoteScheduleCard
                }
                if features.torBlocking { torSection }

                if !lastMultiMacResult.isEmpty {
                    Text(lastMultiMacResult)
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let message = startError ?? coordinator.errorMessage ?? torCoordinator.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }

                Text(
                    "MacLock is a self-boundary, not a security boundary. Safe Mode, another administrator account, or removing the app can bypass it."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(28)
        }
        .frame(width: 520, height: 720)
        .onAppear {
            coordinator.refreshAccessibilityPermission()
            syncDeviceSelection()
        }
        .onChange(of: deviceStore.devices) { _, _ in syncDeviceSelection() }
        .sheet(isPresented: $showingDevices) {
            DevicesSettingsView(
                store: deviceStore,
                scheduleStore: scheduleStore
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            coordinator.refreshAccessibilityPermission()
        }
        .alert("Lock selected Macs?", isPresented: $showingMacConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Lock", role: .destructive) {
                startMacLock(until: pendingMacDeadline ?? Date())
            }
        } message: {
            let deadline = pendingMacDeadline ?? Date()
            Text(
                "Selected Macs will lock until \(deadline.formatted(date: .abbreviated, time: .shortened)). Background work will continue."
            )
        }
        .alert("Schedule selected Macs?", isPresented: $showingMacScheduleConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Schedule", role: .destructive) {
                scheduleMacLock()
            }
        } message: {
            let start = pendingMacStart ?? Date()
            let end = pendingMacDeadline ?? Date()
            let editNotice =
                start.timeIntervalSince(Date()) <= LockCoordinator.editFreezeWindow
                ? "This schedule cannot be changed or cancelled after confirmation."
                : "You can change or cancel this schedule until 30 minutes before it starts."
            Text(
                "Selected Macs will lock at \(start.formatted(date: .abbreviated, time: .shortened)) until \(end.formatted(date: .abbreviated, time: .shortened)). \(editNotice)"
            )
        }
        .alert("Block Tor access?", isPresented: $showingTorConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Block Tor", role: .destructive) {
                startTorLock(until: pendingTorDeadline ?? Date())
            }
        } message: {
            let deadline = pendingTorDeadline ?? Date()
            Text(
                "Tor will be blocked on selected Macs until \(deadline.formatted(date: .abbreviated, time: .shortened)). This cannot be cancelled in MacLock."
            )
        }
        .alert("Block selected apps?", isPresented: $showingAppConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button(pendingAppStart == nil ? "Block Apps" : "Schedule Block", role: .destructive) {
                guard let duration = pendingAppDuration else { return }
                do {
                    if let start = pendingAppStart {
                        try appBlockCoordinator.schedule(startAt: start, duration: duration)
                    } else {
                        try appBlockCoordinator.start(duration: duration)
                    }
                }
                catch { startError = error.localizedDescription }
                pendingAppDuration = nil
                pendingAppStart = nil
            }
        } message: {
            Text("Selected apps will close from \((pendingAppStart ?? Date()).formatted(date: .abbreviated, time: .shortened)) until \((pendingAppStart ?? Date()).addingTimeInterval(pendingAppDuration ?? 0).formatted(date: .abbreviated, time: .shortened)). Save work first. Once the block starts, it cannot be cancelled in MacLock.")
        }
    }

    #if !APP_STORE
    private var appSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                if appBlockCoordinator.isActive {
                    if let start = appBlockCoordinator.scheduledStart,
                       appBlockCoordinator.untilStart > 0 {
                        Text("App block starts \(start.formatted(date: .abbreviated, time: .shortened))")
                        if let end = appBlockCoordinator.deadline {
                            Text("Ends \(end.formatted(date: .abbreviated, time: .shortened))")
                        }
                        Button("Cancel scheduled block") {
                            do { try appBlockCoordinator.cancelSchedule() }
                            catch { startError = error.localizedDescription }
                        }
                    } else {
                        activeLock(
                            title: "App block active",
                            remaining: appBlockCoordinator.remaining,
                            deadline: appBlockCoordinator.deadline,
                            color: .orange,
                            showsDays: false
                        )
                    }
                }
                if let message = appBlockCoordinator.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                Text("Choose apps to close during a timed block on this Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(appBlockCoordinator.selection) { app in
                    HStack {
                        Text(app.name)
                        Spacer()
                        Button("Remove") {
                            appBlockCoordinator.removeApplication(bundleIdentifier: app.bundleIdentifier)
                        }
                        .accessibilityLabel("Remove \(app.name)")
                    }
                }
                Button("Add Application…") { chooseApplication() }
                if !appBlockCoordinator.isActive {
                    HStack(spacing: 8) {
                        ForEach(macPresets, id: \.self) { minutes in
                            Button(presetLabel(minutes)) { setMacDuration(minutes) }
                                .buttonStyle(.bordered)
                        }
                    }
                    durationFields(days: nil, hours: $macHoursText, minutes: $macMinutesText)
                    deadlineRow(
                        label: "Block ends",
                        date: selectedMacDuration.map { Date().addingTimeInterval($0) },
                        invalidText: "Enter 1 minute to 24 hours"
                    )
                    Button("Block Selected Apps Now") {
                        pendingAppDuration = selectedMacDuration
                        pendingAppStart = nil
                        startError = nil
                        showingAppConfirmation = true
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(appBlockCoordinator.selection.isEmpty || selectedMacDuration == nil)
                    Divider()
                    Text("Or block later").font(.headline)
                    Text("Delay before block starts").font(.callout)
                    durationFields(days: nil, hours: $macDelayHoursText, minutes: $macDelayMinutesText)
                    deadlineRow(
                        label: "Block starts",
                        date: selectedMacDelay.map { Date().addingTimeInterval($0) },
                        invalidText: "Enter 1 minute to 24 hours"
                    )
                    Button("Schedule Selected Apps") {
                        let start = Date().addingTimeInterval(selectedMacDelay ?? 0)
                        pendingAppStart = start
                        pendingAppDuration = selectedMacDuration
                        startError = nil
                        showingAppConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(appBlockCoordinator.selection.isEmpty || selectedMacDuration == nil
                        || selectedMacDelay == nil)
                }
                Text("The saved list can be edited anytime. Removing an app does not change a block already running.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(8)
        } label: {
            Label("Selected apps", systemImage: "app.badge")
                .font(.headline)
        }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            do { try appBlockCoordinator.addApplication(at: url) }
            catch { startError = error.localizedDescription }
        }
    }
    #endif

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("MacLock")
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                Spacer()
                Button("Devices…") { showingDevices = true }
                    .accessibilityIdentifier("devicesSettingsButton")
            }
            Text("Put deliberate distance between you and a distraction.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var macSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                if coordinator.isActive {
                    if coordinator.isPending {
                        scheduledMacLock
                    } else {
                        activeLock(
                            title: "Mac lock active",
                            remaining: coordinator.remaining,
                            deadline: coordinator.deadline,
                            color: .red,
                            showsDays: false
                        )
                    }
                }
                HStack(spacing: 8) {
                    ForEach(macPresets, id: \.self) { minutes in
                        Button(presetLabel(minutes)) {
                            setMacDuration(minutes)
                        }
                        .buttonStyle(.bordered)
                        .tint(selectedMacDuration == TimeInterval(minutes * 60) ? .accentColor : .secondary)
                    }
                }

                durationFields(days: nil, hours: $macHoursText, minutes: $macMinutesText)

                deadlineRow(
                    label: "Unlocks",
                    date: selectedMacDuration.map { Date().addingTimeInterval($0) },
                    invalidText: "Enter 1 minute to 24 hours"
                )

                if !coordinator.hasAccessibilityPermission {
                    permissionStatus
                }

                DeviceTargetsView(
                    title: "Lock on",
                    devices: deviceStore.devices,
                    thisMac: $lockThisMac,
                    selectedIDs: $macDeviceIDs
                )

                Button {
                    guard let duration = selectedMacDuration else { return }
                    startError = nil
                    let selectedAt = Date()
                    pendingMacSelectionDate = selectedAt
                    pendingMacDeadline = selectedAt.addingTimeInterval(duration)
                    pendingMacDuration = duration
                    showingMacConfirmation = true
                } label: {
                    Label("Lock Mac Now", systemImage: "lock.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(
                    isSubmitting || (lockThisMac && !coordinator.hasAccessibilityPermission)
                        || selectedMacDuration == nil || !hasMacTargets)

                Divider()
                Text("Or lock later")
                    .font(.headline)
                Text("Delay before lock starts")
                    .font(.callout)
                durationFields(days: nil, hours: $macDelayHoursText, minutes: $macDelayMinutesText)
                deadlineRow(
                    label: "Locks",
                    date: selectedMacDelay.map { Date().addingTimeInterval($0) },
                    invalidText: "Enter 1 minute to 24 hours"
                )
                Button {
                    prepareMacSchedule()
                } label: {
                    Label("Schedule Mac Lock", systemImage: "clock.badge.checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(
                    isSubmitting || (lockThisMac && !coordinator.hasAccessibilityPermission)
                        || selectedMacDuration == nil || selectedMacDelay == nil || !hasMacTargets)
            }
            .padding(8)
        } label: {
            Label("Mac", systemImage: "laptopcomputer")
                .font(.headline)
        }
    }

    private var scheduledMacLock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Mac lock scheduled", systemImage: "clock.fill")
                .font(.title2.weight(.semibold))
            Text("Starts in \(remainingLabel(coordinator.untilStart, showsDays: false))")
                .font(.system(size: 32, weight: .medium, design: .rounded))
                .monospacedDigit()
            if let start = coordinator.scheduledStart, let end = coordinator.deadline {
                Text(
                    "Starts \(start.formatted(date: .abbreviated, time: .shortened)) · Ends \(end.formatted(date: .abbreviated, time: .shortened))"
                )
                .foregroundStyle(.secondary)
                Text(
                    "Changes close \(start.addingTimeInterval(-LockCoordinator.editFreezeWindow).formatted(date: .abbreviated, time: .shortened))."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            if coordinator.canEditSchedule() {
                if editingMacSchedule {
                    Text("Lock duration")
                    durationFields(days: nil, hours: $macHoursText, minutes: $macMinutesText)
                    Text("Delay from now")
                    durationFields(days: nil, hours: $macDelayHoursText, minutes: $macDelayMinutesText)
                    Button("Update schedule") { prepareMacSchedule() }
                        .disabled(selectedMacDuration == nil || selectedMacDelay == nil)
                } else {
                    Button("Edit schedule") { beginEditingMacSchedule() }
                }
                Button("Cancel schedule", role: .destructive) {
                    cancelMacSchedule()
                }
            } else {
                Text("This schedule can no longer be changed or cancelled in MacLock.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var remoteScheduleCard: some View {
        GroupBox("Last confirmed remote schedules") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(scheduleStore.active()) { schedule in
                    if let device = deviceStore.devices.first(where: { $0.id == schedule.deviceID }) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(device.name).fontWeight(.medium)
                            Text(
                                "Starts \(schedule.start.formatted(date: .abbreviated, time: .shortened)) · Ends \(schedule.end.formatted(date: .abbreviated, time: .shortened))"
                            )
                            .font(.callout)
                            if editingRemoteID == schedule.deviceID {
                                Text("Lock duration")
                                durationFields(days: nil, hours: $macHoursText, minutes: $macMinutesText)
                                Text("Delay from now")
                                durationFields(days: nil, hours: $macDelayHoursText, minutes: $macDelayMinutesText)
                                Button("Update schedule") { prepareMacSchedule() }
                                    .disabled(selectedMacDuration == nil || selectedMacDelay == nil || isSubmitting)
                            } else if schedule.start.timeIntervalSinceNow > LockCoordinator.editFreezeWindow {
                                Button("Edit") { beginEditingRemoteSchedule(schedule) }
                            }
                            Button("Cancel schedule", role: .destructive) {
                                cancelRemoteSchedule(schedule)
                            }
                            .disabled(
                                isSubmitting
                                    || schedule.start.timeIntervalSinceNow <= LockCoordinator.editFreezeWindow)
                        }
                        Divider()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var torSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                if torCoordinator.isActive {
                    activeLock(
                        title: "Tor block active",
                        remaining: torCoordinator.remaining,
                        deadline: torCoordinator.deadline,
                        color: .purple,
                        showsDays: true
                    )
                    Text(
                        "Tor Browser and processes named tor or arti are stopped continuously. Brave remains usable, but its Tor mode is disabled."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    ForEach(torPresets, id: \.0) { preset in
                        Button(preset.0) {
                            setTorDuration(preset.1)
                        }
                        .buttonStyle(.bordered)
                        .tint(selectedTorDuration == preset.1 ? .accentColor : .secondary)
                    }
                }

                durationFields(days: $torDaysText, hours: $torHoursText, minutes: $torMinutesText)

                deadlineRow(
                    label: "Block ends",
                    date: selectedTorDuration.map { Date().addingTimeInterval($0) },
                    invalidText: "Enter 1 minute to 999 days"
                )

                DeviceTargetsView(
                    title: "Block Tor on",
                    devices: deviceStore.devices,
                    thisMac: $blockTorHere,
                    selectedIDs: $torDeviceIDs
                )

                Button {
                    guard let duration = selectedTorDuration else { return }
                    startError = nil
                    let selectedAt = Date()
                    pendingTorSelectionDate = selectedAt
                    pendingTorDeadline = selectedAt.addingTimeInterval(duration)
                    pendingTorDuration = duration
                    showingTorConfirmation = true
                } label: {
                    Label("Block Tor Now", systemImage: "network.slash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.large)
                .disabled(isSubmitting || selectedTorDuration == nil || !hasTorTargets)

                Text(
                    "This affects Tor independently of the Mac lock. Once started, MacLock provides no cancel or shorten control."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(8)
        } label: {
            Label("Tor access", systemImage: "network.slash")
                .font(.headline)
        }
    }

    private var permissionStatus: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.circle.fill")
                .foregroundStyle(.orange)
            Text("Accessibility permission is required")
                .font(.callout)
            Spacer()
            Button("Grant Access") {
                coordinator.requestAccessibilityPermission()
            }
        }
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func durationFields(
        days: Binding<String>?,
        hours: Binding<String>,
        minutes: Binding<String>
    ) -> some View {
        HStack(spacing: 8) {
            Text("Custom")
            Spacer()
            if let days {
                durationField("Days", text: days, suffix: "days")
            }
            durationField("Hours", text: hours, suffix: "hours")
            durationField("Minutes", text: minutes, suffix: "minutes")
        }
    }

    private func durationField(_ label: String, text: Binding<String>, suffix: String) -> some View {
        HStack(spacing: 5) {
            TextField("0", text: text)
                .frame(width: 48)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(label)
            Text(suffix)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func deadlineRow(label: String, date: Date?, invalidText: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            if let date {
                Text(date.formatted(date: .abbreviated, time: .shortened))
                    .monospacedDigit()
            } else {
                Text(invalidText)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func activeLock(
        title: String,
        remaining: TimeInterval,
        deadline: Date?,
        color: Color,
        showsDays: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "lock.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(color)
            Text(remainingLabel(remaining, showsDays: showsDays))
                .font(.system(size: 38, weight: .medium, design: .rounded))
                .monospacedDigit()
            if let deadline {
                Text("Ends \(deadline.formatted(date: .abbreviated, time: .shortened))")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var selectedMacDuration: TimeInterval? {
        guard
            let hours = Int(macHoursText.trimmingCharacters(in: .whitespaces)),
            let minutes = Int(macMinutesText.trimmingCharacters(in: .whitespaces)),
            (0...24).contains(hours),
            (0...59).contains(minutes)
        else { return nil }

        let totalMinutes = hours * 60 + minutes
        return (1...1_440).contains(totalMinutes) ? TimeInterval(totalMinutes * 60) : nil
    }

    private var hasMacTargets: Bool { lockThisMac || !macDeviceIDs.isEmpty }
    private var hasTorTargets: Bool { blockTorHere || !torDeviceIDs.isEmpty }

    private func syncDeviceSelection() {
        let current = Set(deviceStore.devices.map(\.id))
        torDeviceIDs.formUnion(current.subtracting(knownDeviceIDs))
        torDeviceIDs.formIntersection(current)
        macDeviceIDs.formIntersection(current)
        knownDeviceIDs = current
    }

    private func resetTargetDefaults() {
        lockThisMac = true
        macDeviceIDs = []
        blockTorHere = true
        torDeviceIDs = Set(deviceStore.devices.map(\.id))
    }

    private func verified(_ response: ControlResponse, for request: ControlRequest) -> Bool {
        guard response.accepted else { return false }
        switch request.operation {
        case .lockMac:
            return response.macStart == nil
                && (response.macEnd ?? .distantPast) >= (request.endAt ?? .distantFuture)
        case .scheduleMac:
            return response.macStart == request.startAt && response.macEnd == request.endAt
        case .cancelMacSchedule: return response.macStart == nil && response.macEnd == nil
        case .blockTor: return (response.torEnd ?? .distantPast) >= (request.endAt ?? .distantFuture)
        case .status: return true
        }
    }

    private func dispatch(
        _ request: ControlRequest,
        locally: Bool,
        to deviceIDs: Set<UUID>
    ) async {
        isSubmitting = true
        defer { isSubmitting = false }
        var results: [String] = []
        for device in deviceStore.devices where deviceIDs.contains(device.id) {
            do {
                let response = try await RemoteControlTransport.send(request, to: device)
                scheduleStore.reconcile(response, for: device.id)
                if verified(response, for: request) {
                    let suffix = response.message == "Accepted" ? "" : " (\(response.message))"
                    results.append("\(device.name): accepted\(suffix)")
                } else {
                    results.append(
                        "\(device.name): \(response.accepted ? "deadline mismatch" : response.message)")
                }
            } catch {
                results.append("\(device.name): \(error.localizedDescription)")
            }
        }
        lastMultiMacResult = results.joined(separator: "\n")
        if locally {
            let response = ControlRequestHandler.handle(
                request, mac: coordinator, tor: torCoordinator,
                torEnabled: features.torBlocking
            )
            results.append(
                "This Mac: \(verified(response, for: request) ? "accepted" : response.message)")
        }
        lastMultiMacResult = results.joined(separator: "\n")
    }

    private var selectedMacDelay: TimeInterval? {
        guard
            let hours = Int(macDelayHoursText.trimmingCharacters(in: .whitespaces)),
            let minutes = Int(macDelayMinutesText.trimmingCharacters(in: .whitespaces)),
            (0...24).contains(hours),
            (0...59).contains(minutes)
        else { return nil }

        let totalMinutes = hours * 60 + minutes
        return (1...1_440).contains(totalMinutes) ? TimeInterval(totalMinutes * 60) : nil
    }

    private var selectedTorDuration: TimeInterval? {
        guard
            let days = Int(torDaysText.trimmingCharacters(in: .whitespaces)),
            let hours = Int(torHoursText.trimmingCharacters(in: .whitespaces)),
            let minutes = Int(torMinutesText.trimmingCharacters(in: .whitespaces)),
            (0...999).contains(days),
            (0...23).contains(hours),
            (0...59).contains(minutes)
        else { return nil }

        let duration = TimeInterval(days * 86_400 + hours * 3_600 + minutes * 60)
        return (TorLockDeadline.minimumDuration...TorLockDeadline.maximumDuration).contains(duration)
            ? duration
            : nil
    }

    private func startMacLock(until deadline: Date) {
        let request = ControlRequest(
            operation: .lockMac,
            issuedAt: Date(),
            selectedAt: pendingMacSelectionDate,
            endAt: deadline
        )
        let local = lockThisMac
        let ids = macDeviceIDs
        Task {
            await dispatch(request, locally: local, to: ids)
            pendingMacSelectionDate = nil
            pendingMacDeadline = nil
            pendingMacDuration = nil
            resetTargetDefaults()
        }
    }

    private func prepareMacSchedule() {
        guard let duration = selectedMacDuration, let delay = selectedMacDelay else { return }
        startError = nil
        let selectedAt = Date()
        let delayWasUnchanged =
            (editingMacSchedule || editingRemoteID != nil)
            && macDelayHoursText == initialMacDelayHoursText
            && macDelayMinutesText == initialMacDelayMinutesText
        let start =
            delayWasUnchanged
            ? (editingRemoteID.flatMap { scheduleStore.schedule(for: $0)?.start }
                ?? coordinator.scheduledStart
                ?? selectedAt.addingTimeInterval(delay))
            : selectedAt.addingTimeInterval(delay)
        pendingMacSelectionDate = selectedAt
        pendingMacStart = start
        pendingMacDeadline = start.addingTimeInterval(duration)
        pendingMacDuration = duration
        showingMacScheduleConfirmation = true
    }

    private func scheduleMacLock() {
        guard let start = pendingMacStart, let duration = pendingMacDuration else { return }
        let request = ControlRequest(
            operation: .scheduleMac, issuedAt: Date(), selectedAt: pendingMacSelectionDate,
            startAt: start, endAt: start.addingTimeInterval(duration)
        )
        let local = editingMacSchedule ? true : (editingRemoteID == nil && lockThisMac)
        let ids: Set<UUID> = editingRemoteID.map { [$0] } ?? (editingMacSchedule ? [] : macDeviceIDs)
        Task {
            await dispatch(request, locally: local, to: ids)
            editingMacSchedule = false
            editingRemoteID = nil
            pendingMacSelectionDate = nil
            pendingMacStart = nil
            pendingMacDeadline = nil
            pendingMacDuration = nil
            resetTargetDefaults()
        }
    }

    private func cancelMacSchedule() {
        let request = ControlRequest(operation: .cancelMacSchedule, issuedAt: Date())
        Task {
            await dispatch(request, locally: true, to: [])
            editingMacSchedule = false
        }
    }

    private func cancelRemoteSchedule(_ schedule: RemoteSchedule) {
        let request = ControlRequest(operation: .cancelMacSchedule, issuedAt: Date())
        Task {
            await dispatch(request, locally: false, to: [schedule.deviceID])
            editingRemoteID = nil
        }
    }

    private func beginEditingRemoteSchedule(_ schedule: RemoteSchedule) {
        let delayMinutes = max(1, Int((schedule.start.timeIntervalSinceNow / 60).rounded(.up)))
        let durationMinutes = Int(schedule.end.timeIntervalSince(schedule.start) / 60)
        macDelayHoursText = String(delayMinutes / 60)
        macDelayMinutesText = String(delayMinutes % 60)
        initialMacDelayHoursText = macDelayHoursText
        initialMacDelayMinutesText = macDelayMinutesText
        setMacDuration(durationMinutes)
        editingRemoteID = schedule.deviceID
        editingMacSchedule = false
    }

    private func beginEditingMacSchedule() {
        guard let start = coordinator.scheduledStart, let end = coordinator.deadline else { return }
        let delayMinutes = max(1, Int((start.timeIntervalSince(Date()) / 60).rounded(.up)))
        let durationMinutes = Int(end.timeIntervalSince(start) / 60)
        macDelayHoursText = String(delayMinutes / 60)
        macDelayMinutesText = String(delayMinutes % 60)
        initialMacDelayHoursText = macDelayHoursText
        initialMacDelayMinutesText = macDelayMinutesText
        setMacDuration(durationMinutes)
        editingMacSchedule = true
        editingRemoteID = nil
    }

    private func startTorLock(until deadline: Date) {
        let request = ControlRequest(
            operation: .blockTor,
            issuedAt: Date(),
            selectedAt: pendingTorSelectionDate,
            endAt: deadline
        )
        let local = blockTorHere
        let ids = torDeviceIDs
        Task {
            await dispatch(request, locally: local, to: ids)
            pendingTorSelectionDate = nil
            pendingTorDeadline = nil
            pendingTorDuration = nil
            resetTargetDefaults()
        }
    }

    private func setMacDuration(_ totalMinutes: Int) {
        macHoursText = String(totalMinutes / 60)
        macMinutesText = String(totalMinutes % 60)
    }

    private func setTorDuration(_ duration: TimeInterval) {
        let totalMinutes = Int(duration / 60)
        torDaysText = String(totalMinutes / 1_440)
        torHoursText = String((totalMinutes % 1_440) / 60)
        torMinutesText = String(totalMinutes % 60)
    }

    private func presetLabel(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h"
    }

    private func durationLabel(_ duration: TimeInterval) -> String {
        let totalMinutes = max(0, Int(duration / 60))
        let days = totalMinutes / 1_440
        let hours = (totalMinutes % 1_440) / 60
        let minutes = totalMinutes % 60
        let parts = [
            days > 0 ? "\(days) \(days == 1 ? "day" : "days")" : nil,
            hours > 0 ? "\(hours) \(hours == 1 ? "hour" : "hours")" : nil,
            minutes > 0 ? "\(minutes) \(minutes == 1 ? "minute" : "minutes")" : nil,
        ].compactMap { $0 }
        return parts.joined(separator: ", ")
    }

    private func remainingLabel(_ remaining: TimeInterval, showsDays: Bool) -> String {
        let totalSeconds = max(0, Int(remaining.rounded(.up)))
        let days = totalSeconds / 86_400
        let hours = (totalSeconds % 86_400) / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        if showsDays || days > 0 {
            return String(format: "%03dd %02d:%02d:%02d", days, hours, minutes, seconds)
        }
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
