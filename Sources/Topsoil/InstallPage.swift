import SwiftUI
import TopsoilKit

/// All there is until Mole is on this Mac: what it is, and one button.
struct InstallPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let working = model.install == .working
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                if working { Dirt().frame(width: 260, height: 120).padding(.bottom, 26) }
                MoleFigure(mood: working ? .digging : .calm, width: 180)
            }
            switch model.install {
            case .idle:
                Text("One thing first").font(.wide(22))
                Text("Topsoil is a window for Mole, a free, open source cleanup tool. Mole does the actual work, and it is not on this Mac yet.")
                    .foregroundStyle(Color.inkSoft).multilineTextAlignment(.center).frame(maxWidth: 440)
                Button("Install Mole") { model.installMole() }.buttonStyle(Pill(main: true)).keyboardShortcut(.defaultAction)
                Text(Mole.brew != nil ? "Installs it with Homebrew." : "Downloads it from Mole's own GitHub page into your home folder. No password needed.").font(.system(size: 12)).foregroundStyle(Color.inkSoft)
            case .working:
                Text("Installing Mole").font(.wide(22))
                Text("This can take a minute.").foregroundStyle(Color.inkSoft)
                DigBar(value: nil).frame(width: 280)
            case .failed(let why):
                Text("Mole could not be installed").font(.wide(22))
                Text("Check that you are online, then try again.").foregroundStyle(Color.inkSoft)
                HStack { Button("Try Again") { model.installMole() }.buttonStyle(Pill(main: true)); Details(text: why) }
            }
            Link("About Mole", destination: URL(string: "https://github.com/tw93/Mole")!).font(.system(size: 12)).padding(.top, 6)
        }
        .foregroundStyle(Color.ink).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.surface)
    }
}
