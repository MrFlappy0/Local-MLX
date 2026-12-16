import SwiftUI

#if DEBUG
struct DebugPerformanceBanner: View {
    var compact: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 8 : 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(compact ? .caption : .body)
                .padding(.top, compact ? 2 : 0)
            VStack(alignment: .leading, spacing: compact ? 2 : 3) {
                Text("Debug build active")
                    .font((compact ? Font.caption : Font.subheadline).weight(.semibold))
                Text("Switch the active scheme's Run configuration to Release for 3×–10× faster MLX token generation.")
                    .font(compact ? .caption2 : .caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.orange.opacity(0.10),
            in: RoundedRectangle(cornerRadius: compact ? 12 : 14, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: compact ? 12 : 14, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
        }
    }
}
#endif
