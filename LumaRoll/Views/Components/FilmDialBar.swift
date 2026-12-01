import SwiftUI

struct FilmDialBar: View {
    @Binding var activeProfile: CameraProfile
    let cameras: [CameraProfile]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(cameras) { camera in
                        let isSelected = (camera.id == activeProfile.id)
                        Button {
                            guard !isSelected else { return }
                            SoundHapticEngine.shared.playDialTick()
                            withAnimation(.easeInOut(duration: 0.18)) {
                                activeProfile = camera
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(camera.accentColor)
                                    .frame(width: 6, height: 6)
                                    .opacity(isSelected ? 1.0 : 0.45)

                                Text(camera.code)
                                    .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .monospaced))
                                    .foregroundColor(isSelected ? .white : Color.white.opacity(0.55))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color(hex: 0x26262B) : Color(hex: 0x151518))
                                    .overlay(
                                        Capsule()
                                            .stroke(
                                                isSelected ? camera.accentColor.opacity(0.75) : Color.white.opacity(0.08),
                                                lineWidth: 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .id(camera.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: activeProfile.id) { newId in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo(newId, anchor: .center)
                }
            }
        }
    }
}
