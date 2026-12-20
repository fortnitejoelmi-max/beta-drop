import SwiftUI

// MARK: - Palette

enum DropPalette {
    static let background = Color(red: 0.012, green: 0.016, blue: 0.045)
    static let accent = Color(red: 0.30, green: 0.64, blue: 1.00)
    static let violet = Color(red: 0.59, green: 0.33, blue: 1.00)
    static let cyan = Color(red: 0.25, green: 0.88, blue: 1.00)

    static func tileGradient(for code: String) -> LinearGradient {
        let palettes: [(Color, Color)] = [
            (Color(red: 0.16, green: 0.45, blue: 0.95), Color(red: 0.45, green: 0.25, blue: 0.95)),
            (Color(red: 0.05, green: 0.65, blue: 0.75), Color(red: 0.10, green: 0.35, blue: 0.95)),
            (Color(red: 0.55, green: 0.30, blue: 0.95), Color(red: 0.90, green: 0.30, blue: 0.60)),
            (Color(red: 0.10, green: 0.55, blue: 0.45), Color(red: 0.15, green: 0.45, blue: 0.90)),
            (Color(red: 0.85, green: 0.45, blue: 0.15), Color(red: 0.85, green: 0.25, blue: 0.35)),
            (Color(red: 0.25, green: 0.35, blue: 0.95), Color(red: 0.20, green: 0.75, blue: 0.85)),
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
                .fill(DropPalette.accent.opacity(0.20))
                .frame(width: 420, height: 420)
                .blur(radius: 130)
                .offset(x: -140, y: -320)
            Circle()
                .fill(DropPalette.violet.opacity(0.16))
                .frame(width: 460, height: 460)
                .blur(radius: 140)
                .offset(x: 160, y: 340)
            Circle()
                .fill(DropPalette.cyan.opacity(0.08))
                .frame(width: 300, height: 300)
                .blur(radius: 110)
                .offset(x: 150, y: -60)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass helpers

extension View {
    func glassCard(cornerRadius: CGFloat = 22) -> some View {
        self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }

    func glassPill() -> some View {
        self.glassEffect(.regular, in: .capsule)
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
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(status.label)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular.tint(tint.opacity(0.30)), in: .capsule)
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
        HStack(spacing: 5) {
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
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular.tint(tint.opacity(0.30)), in: .capsule)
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
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        )
    }
}

// MARK: - Rows & cards

struct BetaRow: View {
    let entry: BetaEntry
    var liveResult: LiveResult? = nil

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
                if let liveResult, liveResult.status != .unchecked {
                    LiveBadge(result: liveResult)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: 18)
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
        .glassCard(cornerRadius: 24)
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
        .glassCard(cornerRadius: 24)
        .padding(.horizontal, 16)
    }
}
