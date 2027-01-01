import SwiftUI

/// The studio's row in the sidebar, which also says that a meeting is being recorded.
struct VoiceStudioSidebarRow: View {
    let isRecording: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text("Voice Studio")
            } icon: {
                if isRecording {
                    Image(systemName: "record.circle.fill").foregroundStyle(.red)
                } else {
                    Image(systemName: "waveform")
                }
            }
        }
        .buttonStyle(.gaugeRow(isSelected: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(isRecording ? Text("Recording") : Text(verbatim: ""))
    }
}

#Preview("Voice Studio Row") {
    VStack(alignment: .leading) {
        VoiceStudioSidebarRow(isRecording: false, isSelected: false) {}
        VoiceStudioSidebarRow(isRecording: true, isSelected: false) {}
        VoiceStudioSidebarRow(isRecording: true, isSelected: true) {}
    }
    .padding()
    .frame(width: 260)
    .environment(\.locale, Locale(identifier: "fr"))
}
