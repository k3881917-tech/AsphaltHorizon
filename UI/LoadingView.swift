import SwiftUI

struct LoadingView: View {
    let fraction: Double
    let stage: String

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bar = min(w * 0.63, h * 0.96)
            ZStack(alignment: .bottom) {
                // Preserve both headlights and the title on 19.5:9 displays.
                Image("TokyoStart").resizable().scaledToFill()
                    .frame(width: w, height: h).clipped().blur(radius: 25).brightness(-0.2)
                Image("TokyoStart").resizable().scaledToFit()
                    .frame(width: w, height: h)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0), .init(color: .white, location: 0.06),
                                .init(color: .white, location: 0.94), .init(color: .clear, location: 1),
                            ], startPoint: .leading, endPoint: .trailing))
                LinearGradient(colors: [.clear, .black.opacity(0.94)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h * 0.24)
                VStack(spacing: h * 0.018) {
                    HStack {
                        Text(stage.uppercased()).tracking(1.3).lineLimit(1).minimumScaleFactor(0.64)
                        Spacer()
                        Text("\(Int(fraction*100))%").monospacedDigit()
                    }.font(.system(size: max(10, h * 0.031), weight: .bold, design: .rounded))
                    ZStack(alignment: .leading) {
                        Capsule().fill(.black.opacity(0.76))
                            .overlay(Capsule().stroke(.cyan.opacity(0.78), lineWidth: 1))
                        Capsule().fill(
                            LinearGradient(
                                colors: [.orange, .yellow, .cyan, .white],
                                startPoint: .leading, endPoint: .trailing)
                        )
                        .frame(width: max(0, (bar - 4) * CGFloat(fraction))).padding(2)
                        .shadow(color: .cyan.opacity(0.9), radius: 5)
                        .animation(.easeOut(duration: 0.12), value: fraction)
                    }.frame(height: max(8, h * 0.023))
                    Text("Три нажатия N₂O подряд включают Shockwave")
                        .font(.system(size: max(10, h * 0.03), weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }.frame(width: bar).foregroundStyle(.white).shadow(radius: 2)
                    .padding(.bottom, max(19, h * 0.048))
                    .accessibilityElement(children: .combine)
            }.frame(width: w, height: h).clipped()
        }
        .ignoresSafeArea()
    }
}
