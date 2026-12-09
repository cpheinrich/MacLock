import MacLockCore
import SwiftUI

struct DeviceTargetsView: View {
    let title: String
    let devices: [RemoteDevice]
    @Binding var thisMac: Bool
    @Binding var selectedIDs: Set<UUID>

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout.weight(.medium))
            Toggle("This Mac", isOn: $thisMac)
            ForEach(devices) { device in
                Toggle(
                    device.name,
                    isOn: Binding(
                        get: { selectedIDs.contains(device.id) },
                        set: { selected in
                            if selected { selectedIDs.insert(device.id) } else { selectedIDs.remove(device.id) }
                        }
                    ))
            }
        }
        .toggleStyle(.checkbox)
    }
}
