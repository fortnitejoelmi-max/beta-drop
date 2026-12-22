import SwiftUI

// MARK: - Palette

enum DropPalette {
    static let background = Color(red: 0.012, green: 0.016, blue: 0.045)
    static let accent = Color(red: 0.30, green: 0.64, blue: 1.00)
    static let violet = Color(red: 0.59, green: 0.33, blue: 1.00)
    static let cyan = Color(red: 0.25, green: 0.88, blue: 1.00)

    static func tileGradient(for code: String) -> LinearGradient {
        // 1.3.0: deeper, desaturated tones – same blue/violet family,
        // less candy. The tile is a fallback, it should stay quiet.
        let palettes: [(Color, Color)] = [
            (Color(red: 0.13, green: 0.32, blue: 0.66), Color(red: 0.29, green: 0.20, blue: 0.60)),
            (Color(red: 0.05, green: 0.42, blue: 0.52), Color(red: 0.08, green: 0.26, blue: 0.64)),
            (Color(red: 0.36, green: 0.22, blue: 0.62), Color(red: 0.58, green: 0.22, blue: 0.42)),
            (Color(red: 0.08, green: 0.38, blue: 0.33), Color(red: 0.11, green: 0.32, blue: 0.62)),
            (Color(red: 0.55, green: 0.32, blue: 0.13), Color(red: 0.56, green: 0.20, blue: 0.27)),
            (Color(red: 0.18, green: 0.26, blue: 0.64), Color(red: 0.15, green: 0.48, blue: 0.58)),
        ]
        let idx = Int(code.hashValue.magnitude) % palettes.count
        let pair = palettes[idx]
        return LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Backdrop

struct AppBackdrop: View {
    var body: some View {
        ZStack {
            DropPalette.background
            Circle()
                .fill(DropPalette.accent.opacity(0.13))
                .frame(width: 420, height: 420)
                .blur(radius: 130)
                .offset(x: -140, y: -320)
            Circle()
                .fill(DropPalette.violet.opacity(0.10))
                .frame(width: 460, height: 460)
                .blur(radius: 140)
                .offset(x: 160, y: 340)
            Circle()
                .fill(DropPalette.cyan.opacity(0.05))
                .frame(width: 300, height: 300)
                .blur(radius: 110)
                .offset(x: 150, y: -60)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass helpers

extension View {
    /// Real Liquid Glass. EXPENSIVE: every glassEffect is a live
    /// compositing surface, so since 1.3.0 this is reserved for a few
    /// non-repeated hero elements (CheckAllBar, detail header, home
    /// stats card). Anything that repeats in a list uses softCard /
    /// softPill instead – hundreds of glass surfaces were the main
    /// cause of the scroll lag in 1.2.0.
    func glassCard(cornerRadius: CGFloat = 22) -> some View {
        self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }

    func glassPill() -> some View {
        self.glassEffect(.regular, in: .capsule)
    }

    /// Cheap glass-look card (1.3.0): a translucent fill plus a fine
    /// hairline stroke. No live blur, no compositing surface – reads
    /// as dark frosted glass over the backdrop but costs virtually
    /// nothing, so lists can scroll at full frame rate.
    func softCard(cornerRadius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.065), Color.white.opacity(0.035)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            }
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            }
    }

    /// Cheap glass-look capsule, same idea as softCard.
    func softPill(fill: Color = Color.white.opacity(0.06),
                  stroke: Color = Color.white.opacity(0.09)) -> some View {
        self
            .background { Capsule().fill(fill) }
            .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
    }
}

// MARK: - Badges

struct StatusBadge: View {
    let status: BetaStatus

    private var tint: Color {
        switch status {
        case .open: return .green
        case .full: return .orange
        case .closed: return .red
        case .unknown: return .gray
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tint.opacity(0.85))
                .frame(width: 6, height: 6)
            Text(status.label)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .softPill(fill: tint.opacity(0.13), stroke: tint.opacity(0.20))
    }
}

struct LiveBadge: View {
    let result: LiveResult

    private var tint: Color {
        switch result.status {
        case .open: return .green
        case .full: return .orange
        case .closed: return .red
        case .checking: return DropPalette.accent
        case .failed: return .gray
        case .unchecked: return .gray
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if result.status == .checking {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Image(systemName: result.status == .unchecked ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right")
                    .font(.system(size: 8, weight: .bold))
            }
            Text(result.status.label)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .softPill(fill: tint.opacity(0.13), stroke: tint.opacity(0.20))
    }
}

/// The live badge slot inside a row (1.3.0). Observes the LiveChecker
/// itself, so ONLY this tiny badge re-renders when a check result
/// arrives – until 1.2.0 the whole list body observed the checker and
/// every single result rebuilt every visible row.
struct LiveSlot: View {
    let code: String
    @EnvironmentObject private var liveChecker: LiveChecker

    var body: some View {
        let result = liveChecker.result(for: code)
        if result.status != .unchecked {
            LiveBadge(result: result)
        }
    }
}

// MARK: - Icon tile (letter avatar – fallback when a beta has no real icon)

struct BetaTile: View {
    let entry: BetaEntry
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(DropPalette.tileGradient(for: entry.code))
            Text(entry.initial)
                .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        )
    }
}

// MARK: - Rows & cards

struct BetaRow: View {
    let entry: BetaEntry

    var body: some View {
        HStack(spacing: 12) {
            BetaIconView(entry: entry)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if entry.isTop {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.yellow)
                    }
                }
                Text(entry.developer.isEmpty ? entry.category : entry.developer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 5) {
                StatusBadge(status: entry.status)
                LiveSlot(code: entry.code)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .softCard(cornerRadius: 18)
        .contentShape(Rectangle())
    }
}

struct TopBetaCard: View {
    let entry: BetaEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                BetaIconView(entry: entry, size: 54)
                Spacer()
                StatusBadge(status: entry.status)
            }
            Text(entry.name)
                .font(.headline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(entry.developer.isEmpty ? entry.category : entry.developer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Image(systemName: CategoryStyle.icon(for: entry.category))
                    .font(.system(size: 10, weight: .semibold))
                Text(entry.category)
                    .font(.caption2.weight(.medium))
            }
            .foregroundStyle(DropPalette.accent)
        }
        .padding(14)
        .frame(width: 178, height: 178, alignment: .top)
        .softCard(cornerRadius: 24)
    }
}

/// One-tap live check for a whole list: prominent button, live progress
/// ("23 / 80 geprüft") with cancel, and an honest throttling note when
/// Apple seems to rate-limit the page reads. Shared by the home screen,
/// filtered lists and search results; the Live tab has its own header.
struct CheckAllBar: View {
    let entries: [BetaEntry]
    @EnvironmentObject private var liveChecker: LiveChecker

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if liveChecker.isCheckingAll {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text("\(liveChecker.progressDone) / \(liveChecker.progressTotal) geprüft")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Spacer()
                    Button("Abbrechen") { liveChecker.cancelCheckAll() }
                        .font(.subheadline.weight(.semibold))
                }
                ProgressView(value: Double(liveChecker.progressDone), total: Double(max(liveChecker.progressTotal, 1)))
            } else {
                Button {
                    liveChecker.checkAll(entries)
                } label: {
                    Label("Alle live prüfen", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.glassProminent)
                .disabled(entries.isEmpty)
            }
            if liveChecker.throttleSuspected {
                Label("Apple drosselt gerade möglicherweise die Anfragen – einige Prüfungen schlagen fehl. Einfach später noch einmal prüfen.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.bold))
                .tracking(-0.2)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(DropPalette.accent)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .softCard(cornerRadius: 24)
        .padding(.horizontal, 16)
    }
}
