import SwiftUI

/// The note for someone who hasn't set up a watch yet. It shows once.
struct WelcomeView: View {
    let done: () -> Void

    static let seenKey = "welcomeSeen"
    private static let guide = URL(string: "https://github.com/mjgagz/galaxios-es/blob/main/SETUP.md")!

    /// Never for someone whose watch is already here, also when they update from a version without this note.
    nonisolated static func isDue(seen: Bool, hasWatch: Bool) -> Bool { !seen && !hasWatch }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(spacing: 10) {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.system(size: 54))
                        .foregroundStyle(.tint)
                    Text("Bienvenido a Galaxios")
                        .font(.largeTitle.bold())
                    Text("Tu reloj y tu iPhone, juntos.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 44)

                step(
                    "¿Sin teléfono Android?", symbol: "sparkles", color: .orange,
                    "Si el reloj está en la pantalla inicial: toca el ícono Wear unas 5 veces y mantenlo presionado 3 a 4 segundos para ir al inicio."
                )
                step(
                    "Instala Galaxios en el reloj", symbol: "wifi", color: .blue,
                    "Instala Galaxios.apk en tu Galaxy Watch por Wi-Fi (por ejemplo con AnExplorer) sin necesidad de PC."
                )
                step(
                    "Vincúlalos", symbol: "link", color: .green,
                    "En Galaxios del reloj toca Conectar. Después toca Galaxios en Configuración > Bluetooth en este iPhone."
                )
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 14) {
                Button(action: done) {
                    Text("Comenzar").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Link("Abrir guía de configuración", destination: Self.guide)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .background(.bar)
        }
    }

    private func step(_ title: String, symbol: String, color: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
