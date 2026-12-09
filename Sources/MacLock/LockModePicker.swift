import AppKit
import SwiftUI

#if !APP_STORE
struct LockModePicker: NSViewRepresentable {
    @Binding var selection: Int

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: ["Entire Mac", "Selected apps"],
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.selectSegment(_:))
        )
        control.segmentStyle = .rounded
        control.segmentDistribution = .fillEqually
        control.setImage(NSImage(systemSymbolName: "laptopcomputer", accessibilityDescription: nil), forSegment: 0)
        control.setImage(NSImage(systemSymbolName: "app.badge", accessibilityDescription: nil), forSegment: 1)
        control.setAccessibilityLabel("Lock mode")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.selectedSegment = selection
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        let size = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    @MainActor
    final class Coordinator: NSObject {
        var selection: Binding<Int>

        init(selection: Binding<Int>) {
            self.selection = selection
        }

        @objc func selectSegment(_ control: NSSegmentedControl) {
            selection.wrappedValue = control.selectedSegment
        }
    }
}
#endif
