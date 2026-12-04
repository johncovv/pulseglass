import SwiftUI
import PulseCore

struct WidgetView: View {
    let config: WidgetConfig
    var onRemove: () -> Void
    var onChange: (WidgetConfig) -> Void
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    @Environment(AppActions.self) private var actions

    var body: some View {
        GlassCard(cornerRadius: 26) {
            switch config.size {
            case .small: SmallTile(metric: config.metrics.first ?? .cpu)
            case .medium: VStack(spacing: 10) { ForEach(config.metrics, id: \.self) { CompactRow(metric: $0) } }
            case .large:
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(config.metrics, id: \.self) { SmallTile(metric: $0, compact: true) }
                }
            }
        }
        .overlay(alignment: .topTrailing) { if actions.isEditing { editControls } }
        .overlay {
            if actions.isEditing {
                RoundedRectangle(cornerRadius: 26).strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
        .frame(width: config.size.size.width, height: config.size.size.height)
    }

    private var editControls: some View {
        HStack(spacing: 6) {
            Menu {
                Picker("Camada", selection: binding(\.layer)) {
                    ForEach(WidgetLayer.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Section("Métricas") {
                    ForEach(Metric.allCases) { m in
                        Toggle(m.title, isOn: Binding(
                            get: { config.metrics.contains(m) },
                            set: { on in
                                var c = config
                                c.metrics = on ? Array((c.metrics + [m]).suffix(c.size.maxMetrics)) : c.metrics.filter { $0 != m }
                                if !c.metrics.isEmpty { onChange(c) }
                            }))
                    }
                }
            } label: { Image(systemName: "slider.horizontal.3") }
                .menuStyle(.button).menuIndicator(.hidden).fixedSize()
            Button("Remover", systemImage: "xmark", action: onRemove).labelStyle(.iconOnly)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .padding(8)
    }

    private func binding<T>(_ path: WritableKeyPath<WidgetConfig, T>) -> Binding<T> {
        Binding(get: { config[keyPath: path] }, set: { var c = config; c[keyPath: path] = $0; onChange(c) })
    }
}

/// Tile de uma métrica: valor grande + sparkline.
struct SmallTile: View {
    let metric: Metric
    var compact = false
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(metric.title, systemImage: MetricSummary.symbol(for: metric, in: store))
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(MetricSummary.value(for: metric, in: store, unit: prefs.temperatureUnit))
                .font(.system(size: compact ? 22 : 30, weight: .semibold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(MetricSummary.level(for: metric, in: store).color)
                .contentTransition(.numericText())
            if let series = WidgetSeries.series(for: metric) {
                HistorySparkline(history: store.history(series.0), range: series.1, tint: series.2)
            } else { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct CompactRow: View {
    let metric: Metric
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: MetricSummary.symbol(for: metric, in: store)).frame(width: 20).foregroundStyle(.secondary)
            Text(MetricSummary.value(for: metric, in: store, unit: prefs.temperatureUnit))
                .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                .foregroundStyle(MetricSummary.level(for: metric, in: store).color)
                .frame(minWidth: 90, alignment: .leading).lineLimit(1).minimumScaleFactor(0.6)
            if let series = WidgetSeries.series(for: metric) {
                HistorySparkline(history: store.history(series.0), range: series.1, tint: series.2)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

enum WidgetSeries {
    static func series(for metric: Metric) -> (Series, ClosedRange<Double>?, Color)? {
        switch metric {
        case .cpu: (.cpu, 0...1, .accentColor)
        case .gpu: (.gpu, 0...1, .purple)
        case .memory: (.memory, 0...1, .teal)
        case .sensors: (.temperature, 20...100, .orange)
        case .network: (.netDown, nil, .blue)
        case .disk: (.diskWrite, nil, .pink)
        case .battery: nil
        }
    }
}
