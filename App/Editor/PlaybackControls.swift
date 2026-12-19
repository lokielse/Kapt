import SwiftUI

/// Kap's hover controls over the video: play/pause and time · trim bar · duration and mute.
struct PlaybackControls: View {
    @Bindable var document: EditorDocument
    let thumbnails: ThumbnailCache

    var body: some View {
        HStack(spacing: 12) {
            Button { document.togglePlay() } label: {
                Image(systemName: document.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .frame(width: 26, height: 26)
                    .shadow(color: .black.opacity(0.4), radius: 2)
            }
            .buttonStyle(.plain)
            .help(document.isPlaying ? "Pause (Space)" : "Play (Space)")
            .accessibilityLabel(document.isPlaying ? "Pause" : "Play")
            Text(document.currentTime.clockString).frame(width: 46, alignment: .leading)
            TrimBar(document: document, thumbnails: thumbnails)
            Text(document.duration.clockString).frame(width: 46, alignment: .trailing)
            Button { document.isMuted.toggle() } label: {
                Image(systemName: document.isMuted || !document.hasAudio ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 15))
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.4), radius: 2)
            }
            .buttonStyle(.plain)
            .disabled(!document.hasAudio)
            .opacity(document.hasAudio ? 1 : 0.4)
            .help(document.hasAudio ? (document.isMuted ? "Unmute" : "Mute") : "No audio")
            .accessibilityLabel(document.isMuted ? "Unmute" : "Mute")
        }
        .font(.system(size: 12).monospacedDigit())
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 40)
        .padding(.bottom, 14)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
    }
}
