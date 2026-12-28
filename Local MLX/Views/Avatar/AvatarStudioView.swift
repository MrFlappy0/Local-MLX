import SwiftUI
import WidgetKit

/// Every choice that makes up the avatar. It edits a value, so it works in the introduction and
/// in Settings alike.
struct AvatarStudio: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var style: AvatarStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            palettes
            colorPickers
            optionRow("Head", options: AvatarStyle.HeadShape.allCases, path: \.head) { $0.title }
            optionRow("Eyes", options: AvatarStyle.Eyes.allCases, path: \.eyes) { $0.title }
            optionRow("Mouth", options: AvatarStyle.Mouth.allCases, path: \.mouth) { $0.title }
            optionRow("Antenna", options: AvatarStyle.Antenna.allCases, path: \.antenna) { $0.title }
            optionRow("Ears", options: AvatarStyle.Ears.allCases, path: \.ears) { $0.title }
            optionRow("Accessory", options: AvatarStyle.Accessory.allCases, path: \.accessory) { $0.title }
            HStack {
                Button("Surprise Me", systemImage: "dice") {
                    var generator = SystemRandomNumberGenerator()
                    withAnimation(.bouncy) { style = .surprise(using: &generator) }
                }
                Spacer()
                Button("Reset", systemImage: "arrow.counterclockwise") {
                    withAnimation(.smooth) { style = .standard }
                }
                .disabled(style == .standard)
            }
            .buttonStyle(.bordered)
        }
    }

    private var palettes: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(AvatarStyle.palettes.enumerated()), id: \.offset) { index, palette in
                    let isSelected = style == style.recoloured(like: palette)
                    Button {
                        withAnimation(.smooth) { style = style.recoloured(like: palette) }
                    } label: {
                        Circle()
                            .fill(LinearGradient(
                                colors: [palette.top.color, palette.bottom.color],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .frame(width: 34, height: 34)
                            .padding(4)
                            .overlay {
                                Circle().strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2.5)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Color set \(index + 1)"))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var colorPickers: some View {
        // One column when very large text leaves no room for two names.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 240 : 140), spacing: 12)], spacing: 8) {
            colorPicker("Top", \.top)
            colorPicker("Bottom", \.bottom)
            colorPicker("Glow", \.glow)
            colorPicker("Visor", \.visor)
        }
    }

    private func colorPicker(_ title: LocalizedStringKey, _ path: WritableKeyPath<AvatarStyle, AvatarStyle.Paint>) -> some View {
        ColorPicker(
            title,
            selection: Binding(
                get: { style[keyPath: path].color },
                set: { style[keyPath: path] = AvatarStyle.Paint($0) }
            ),
            supportsOpacity: false
        )
    }

    private func optionRow<Option: Hashable>(
        _ title: LocalizedStringKey,
        options: [Option],
        path: WritableKeyPath<AvatarStyle, Option>,
        name: @escaping (Option) -> Text
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.self) { option in
                        let isSelected = style[keyPath: path] == option
                        Button {
                            withAnimation(.bouncy) { style[keyPath: path] = option }
                        } label: {
                            LocalMLXAvatar(size: 46, style: preview(path, option))
                                .padding(6)
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08),
                                    in: .rect(cornerRadius: LocalMLXTheme.Radius.control)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control)
                                        .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name(option))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
    }

    private func preview<Option>(_ path: WritableKeyPath<AvatarStyle, Option>, _ option: Option) -> AvatarStyle {
        var preview = style
        preview[keyPath: path] = option
        return preview
    }
}

private extension AvatarStyle.HeadShape {
    var title: Text {
        switch self {
        case .soft: Text("Soft")
        case .round: Text("Round")
        case .square: Text("Square")
        }
    }
}

private extension AvatarStyle.Eyes {
    var title: Text {
        switch self {
        case .pill: Text("Capsule")
        case .round: Text("Round")
        case .square: Text("Square")
        case .happy: Text("Happy")
        }
    }
}

private extension AvatarStyle.Mouth {
    var title: Text {
        switch self {
        case .line: Text("Line")
        case .smile: Text("Smile")
        case .none: Text("None")
        }
    }
}

private extension AvatarStyle.Antenna {
    var title: Text {
        switch self {
        case .single: Text("Single")
        case .double: Text("Double")
        case .bolt: Text("Bolt")
        case .none: Text("None")
        }
    }
}

private extension AvatarStyle.Ears {
    var title: Text {
        switch self {
        case .capsule: Text("Capsule")
        case .round: Text("Round")
        case .cat: Text("Cat")
        case .none: Text("None")
        }
    }
}

private extension AvatarStyle.Accessory {
    var title: Text {
        switch self {
        case .none: Text("None")
        case .glasses: Text("Glasses")
        case .headphones: Text("Headphones")
        case .crown: Text("Crown")
        case .bowTie: Text("Bow Tie")
        }
    }
}

/// The saved avatar, with its editor, as shown from Settings.
struct AvatarStudioSheet: View {
    @AppStorage(AvatarStyle.storageKey, store: AvatarStyle.defaults) private var data: Data?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    PointerFollowingAvatar(size: 150)
                        .padding(.top, 12)
                    AvatarStudio(style: Binding(
                        get: { AvatarStyle(data: data) },
                        set: { data = $0.data }
                    ))
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .followsTouch()
            .tracksPointer()
            .navigationTitle("Your Avatar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 520, height: 640)
        #endif
        .onDisappear { WidgetCenter.shared.reloadAllTimelines() }
    }
}

#Preview {
    AvatarStudioSheet()
}
