import ActivityKit
import SwiftUI
import WidgetKit

// Il widget del contapose e il tagliando del laboratorio. Le facce sono disegnate in `Estensioni/Comune/Facce.swift`;
// qui c'è solo quello che serve a iOS per mostrarle.

struct VoceContapose: TimelineEntry {
    let date: Date
    /// Il rullino in macchina; vuoto finché l'app non ne ha lasciato uno.
    let vetrina: Vetrina?
}

struct FonteContapose: TimelineProvider {
    func placeholder(in context: Context) -> VoceContapose {
        VoceContapose(date: Date(), vetrina: .esempio)
    }

    func getSnapshot(in context: Context, completion: @escaping (VoceContapose) -> Void) {
        completion(VoceContapose(date: Date(), vetrina: Vetrina.leggi() ?? (context.isPreview ? .esempio : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VoceContapose>) -> Void) {
        let ora = Date()
        let vetrina = Vetrina.leggi()
        var voci = [VoceContapose(date: ora, vetrina: vetrina)]
        // all'ora del ritiro la riga del laboratorio cambia da sola; per il resto è l'app che avvisa quando c'è da ridisegnare
        if let ritiro = vetrina?.ritiro, ritiro > ora { voci.append(VoceContapose(date: ritiro, vetrina: vetrina)) }
        completion(Timeline(entries: voci, policy: .never))
    }
}

struct WidgetContapose: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Vetrina.widget, provider: FonteContapose()) { voce in
            VistaContapose(voce: voce)
        }
        .configurationDisplayName("Contapose")
        .description("Quante pose hai scattato sul rullino che c'è in macchina.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct VistaContapose: View {
    @Environment(\.widgetFamily) private var famiglia
    @Environment(\.widgetRenderingMode) private var resa
    let voce: VoceContapose

    var body: some View {
        switch famiglia {
        case .accessoryCircular:
            Group {
                if let v = voce.vetrina { FacciaTonda(v: v) } else { FacciaTonda(v: .esempio).opacity(0.4) }
            }
            .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        case .accessoryRectangular:
            Group {
                if let v = voce.vetrina { FacciaRiga(v: v, ora: voce.date) } else { FacciaVuota() }
            }
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Group {
                if let v = voce.vetrina {
                    Text(verbatim: v.frazione + " · " + v.pellicola)
                } else {
                    Text(verbatim: "Rullino")
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        default:
            let larga = famiglia == .systemMedium
            Group {
                if let v = voce.vetrina {
                    if resa == .fullColor {
                        if larga { FacciaLarga(v: v, ora: voce.date) } else { FacciaPiccola(v: v) }
                    } else {
                        FacciaSemplice(v: v, ora: voce.date, larga: larga)
                    }
                } else {
                    FacciaVuota().foregroundStyle(Smalto.bianco)
                }
            }
            .containerBackground(for: .widget) { Color(red: 0.072, green: 0.070, blue: 0.066) }
        }
    }
}

// MARK: - L'attesa del laboratorio

struct WidgetAttesa: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AttesaLaboratorio.self) { contesto in
            Tagliando(r: contesto.attributes.ricevuta(contesto.state), pronte: contesto.isStale || contesto.state.ritiro <= Date())
                .activityBackgroundTint(Smalto.carta)
                .activitySystemActionForegroundColor(Smalto.stampa)
        } dynamicIsland: { contesto in
            let ritiro = contesto.state.ritiro
            let pronte = contesto.isStale || ritiro <= Date()
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: Parole.dette("BUSTA N.")).font(.targa(9)).tracking(1.2).foregroundStyle(Smalto.bianco.opacity(0.7))
                        Text(verbatim: "\(contesto.attributes.busta)").font(.manifesto(24)).foregroundStyle(Smalto.arancio)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(verbatim: Parole.dette("RITIRO")).font(.targa(9)).tracking(1.2).foregroundStyle(Smalto.bianco.opacity(0.7))
                        Text(ritiro, style: .time).font(.manifesto(24)).foregroundStyle(Smalto.bianco)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(verbatim: contesto.attributes.pellicola + " · " + Parole.dette("%d pose", contesto.attributes.pose))
                                .font(.battuto(13)).foregroundStyle(Smalto.bianco)
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 8)
                            if pronte {
                                Text(verbatim: Parole.dette("PRONTE")).font(.targa(11)).tracking(1.5).foregroundStyle(Smalto.arancio)
                            } else {
                                Text(timerInterval: Date()...max(Date(), ritiro), countsDown: true)
                                    .font(.targa(13)).foregroundStyle(Smalto.arancio)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 70, alignment: .trailing)
                            }
                        }
                        if !pronte {
                            ProgressView(timerInterval: min(contesto.attributes.consegna, ritiro)...ritiro, countsDown: false,
                                         label: { EmptyView() }, currentValueLabel: { EmptyView() })
                                .progressViewStyle(.linear)
                                .tint(Smalto.arancio)
                        }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Caricatore().frame(width: 14, height: 18)
            } compactTrailing: {
                if pronte {
                    Text(verbatim: "OK").font(.targa(12)).foregroundStyle(Smalto.arancio)
                } else {
                    Text(timerInterval: Date()...max(Date(), ritiro), countsDown: true)
                        .font(.targa(12)).foregroundStyle(Smalto.arancio)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 44, alignment: .trailing)
                }
            } minimal: {
                Caricatore().frame(width: 13, height: 17)
            }
            .keylineTint(Smalto.arancio)
        }
    }
}
