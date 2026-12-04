//
//  VerseLedgerTrendView.swift
//  XJournal AI
//
//  In-app trend of Model G verse scores — reads Documents/verse_ledger.jsonl (VerseLedgerLog),
//  so insight about generations accumulates and is viewable without leaving the app.
//

import SwiftUI

struct VerseLedgerTrendView: View {
    @State private var selectedEntry: VerseLedgerEntry?
    @State private var entries: [VerseLedgerEntry] = []

    private var recent: [VerseLedgerEntry] { Array(entries.suffix(40)) }
    private var meanNet: Double { entries.isEmpty ? 0 : entries.map(\.net).reduce(0, +) / Double(entries.count) }
    private var lastNet: Double { entries.last?.net ?? 0 }

    var body: some View {
        Group {
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.largeTitle).foregroundStyle(Momentum.contentSecondary)
                    Text("No scores yet").font(.headline)
                    Text("Generate a verse with Model G and its score appears here.")
                        .font(.caption).foregroundStyle(Momentum.contentSecondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 40)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 24) {
                        stat("Latest", lastNet)
                        stat("Average", meanNet)
                        stat("Count", Double(entries.count), isCount: true)
                    }
                    sparkline
                    Text("Recent generations").font(.headline)
                    ForEach(recent.reversed()) { entry in
                        Button { selectedEntry = entry } label: { row(entry).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens generated text and feedback")
                    }
                    if let url = VerseLedgerLog.shared.fileURL {
                        ShareLink("Export generation log", item: url)
                    }
                    if FileManager.default.fileExists(atPath: GenerationFeedbackLog.shared.fileURL.path) {
                        ShareLink("Export feedback log", item: GenerationFeedbackLog.shared.fileURL)
                    }
                }
                .padding()
            }
        }
        .sheet(item: $selectedEntry) { entry in
            GenerationReviewSheet(entry: entry)
        }
        .onAppear { entries = VerseLedgerLog.shared.loadAll() }
    }

    private func stat(_ label: String, _ value: Double, isCount: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Momentum.contentSecondary)
            Text(isCount ? "\(Int(value))" : String(format: "%.0f", value))
                .font(.title2.weight(.bold).monospacedDigit())
        }
    }

    private func color(for net: Double) -> Color {
        net >= 65 ? .green : (net >= 50 ? .yellow : .red)
    }

    private var sparkline: some View {
        let nets = recent.map(\.net)
        let maxN = max(nets.max() ?? 100, 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text("NET over recent generations (green ≥ 65 goal)")
                .font(.caption).foregroundStyle(Momentum.contentSecondary)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(nets.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(color(for: nets[i]).opacity(0.85))
                        .frame(height: max(2, CGFloat(nets[i] / maxN) * 80))
                }
            }
            .frame(height: 80)
        }
    }

    private func row(_ e: VerseLedgerEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.source).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Text(String(format: "rhyme %.0f · inner %.0f · jargon %.0f · smart %.0f · −rep %.0f −exp %.0f",
                            e.endRhyme, e.innerRhyme, e.jargon, e.smart,
                            e.repetitionPenalty, e.overExplainPenalty))
                    .font(.caption2).foregroundStyle(Momentum.contentSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text(String(format: "%.0f", e.net))
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(color(for: e.net))
        }
        .padding(.vertical, 4)
    }
}

private struct GenerationReviewSheet: View {
    let entry: VerseLedgerEntry
    @Environment(\.dismiss) private var dismiss
    @State private var rating: String?
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(entry.source).font(.headline)
                    Text("Score: \(Int(entry.net))").font(.title2.bold())
                    Text(entry.generatedText ?? "Generated text was not saved for this older entry.")
                        .font(.body)
                        .lineSpacing(8)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if entry.generatedText != nil {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) {
                                feedbackButton("up", title: "Thumbs up", icon: "hand.thumbsup")
                                feedbackButton("down", title: "Thumbs down", icon: "hand.thumbsdown")
                            }
                            VStack(alignment: .leading, spacing: 12) {
                                feedbackButton("up", title: "Thumbs up", icon: "hand.thumbsup")
                                feedbackButton("down", title: "Thumbs down", icon: "hand.thumbsdown")
                            }
                        }
                    }
                    if let saveError { Text(saveError).foregroundStyle(.red) }
                    if rating != nil { Text("Feedback saved on this device.").font(.caption) }
                    if FileManager.default.fileExists(atPath: GenerationFeedbackLog.shared.fileURL.path) {
                        ShareLink("Export feedback log", item: GenerationFeedbackLog.shared.fileURL)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Generation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { rating = GenerationFeedbackLog.shared.latestRating(for: entry) }
        }
    }

    private func feedbackButton(_ value: String, title: String, icon: String) -> some View {
        Button {
            do {
                try GenerationFeedbackLog.shared.record(entry, rating: value)
                rating = value
                saveError = nil
            } catch {
                saveError = "Could not save feedback: \(error.localizedDescription)"
            }
        } label: {
            Label(title, systemImage: rating == value ? icon + ".fill" : icon)
                .padding(12)
                .background(Momentum.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
        }
        .accessibilityAddTraits(rating == value ? .isSelected : [])
    }
}
