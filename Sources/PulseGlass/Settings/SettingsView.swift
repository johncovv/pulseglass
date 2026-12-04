import SwiftUI
import ServiceManagement
import PulseCore

struct SettingsView: View {
    @Environment(Preferences.self) private var prefs
    @Environment(AppActions.self) private var actions

    var body: some View {
        TabView {
            Tab("Menu bar", systemImage: "menubar.rectangle") { MenuBarSettings() }
            Tab("Geral", systemImage: "gearshape") { GeneralSettings() }
        }
        .frame(width: 480, height: 400)
    }
}

struct MenuBarSettings: View {
    @Environment(Preferences.self) private var prefs
    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section(header: Text("Na menu bar (arraste para ordenar)"),
                    footer: Text("O item fica laranja/vermelho quando temperatura ou pressão de memória passam do limite, mesmo que não estejam na barra.")) {
                List {
                    ForEach(prefs.menuBarMetrics) { metric in
                        HStack {
                            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                            Text(metric.title)
                            Spacer()
                            Button("Remover", systemImage: "minus.circle.fill") {
                                prefs.menuBarMetrics.removeAll { $0 == metric }
                            }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.red)
                            .disabled(prefs.menuBarMetrics.count == 1)
                        }
                    }
                    .onMove { prefs.menuBarMetrics.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(minHeight: 150)
            }
            let available = BarItem.allCases.filter { !prefs.menuBarMetrics.contains($0) }
            if !available.isEmpty {
                Section("Adicionar") {
                    ForEach(available) { metric in
                        Button { prefs.menuBarMetrics.append(metric) } label: {
                            Label(metric.title, systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Button("Restaurar padrão (CPU e Memória)") { prefs.menuBarMetrics = MetricSummary.defaultMenuBar }
        }
        .formStyle(.grouped)
    }
}

struct GeneralSettings: View {
    @Environment(Preferences.self) private var prefs
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var error: String?
    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Toggle("Abrir ao iniciar sessão", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); error = nil }
                    catch { self.error = error.localizedDescription; launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            Picker("Temperatura", selection: $prefs.temperatureUnit) {
                Text("Celsius").tag(TemperatureUnit.celsius)
                Text("Fahrenheit").tag(TemperatureUnit.fahrenheit)
            }
        }
        .formStyle(.grouped)
    }
}
