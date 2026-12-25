#if os(iOS)
// Compiled into TWO targets: the widget extension that ships it, and SproutTests, which renders
// these views to check their layout in every state without a phone. The extension compiles `Shared/`
// itself; the test target gets those types from the Sprout module instead, hence the conditional
// import.
#if SPROUT_TESTS
@testable import Sprout
#endif

import ActivityKit
import SwiftUI
import WidgetKit

/// The lock-screen card and Dynamic Island for a print (or an AMS drying cycle).
///
/// Everything here renders from the fixed `LAColors` hexes rather than the app's theme, because a
/// card pushed by the server has no idea what theme the phone is on and must look identical either
/// way.
struct PrintActivityWidget: Widget {
    /// Horizontal breathing room for content that sits near the expanded Dynamic Island's rounded
    /// corners.
    ///
    /// The system does not inset for the corner ARC, only for the bounds, so a glyph in the top or
    /// bottom row gets sliced by the curve while the middle of the same row is fine. Seen in the
    /// field as "Layer 379/590" rendering as "ayer 379/590" and a countdown losing its last digit.
    /// Applied to every row alike, so the label, the tile and the counters share one margin.
    static let cornerInset: CGFloat = 10

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrintActivityAttributes.self) { context in
            LockScreenCard(state: context.state, printerId: context.attributes.printerId)
                // The card pins ONE dark background for both appearances, but its text uses adaptive
                // semantic styles (.primary/.secondary/.tertiary). In light appearance those resolve
                // to black — the 19pt finish time, the card's headline, rendered near-black on a
                // near-black card. live-activities.md:203: "If you use a custom background color,
                // choose a color that works well in both modes or a different color for each
                // appearance." The background is already committed to dark, so commit the scheme too
                // rather than auditing every foreground.
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let tint = Color(hexString: context.state.tint)
            return DynamicIsland {
                // The same layout as the lock-screen card (HIG, Live Activities → Lock Screen: "use a
                // layout similar to the expanded presentation"): state and finish time on either
                // side of the camera, everything else in the full-width bottom region.
                //
                // No artwork beside the camera. The system masks these regions to a rounded shape
                // concentric with the island, so a 16 pt glyph there lost its outer half to the
                // curve, and the centre region floated the name under the camera, aligned with
                // nothing.
                DynamicIslandExpandedRegion(.leading, priority: 1) {
                    CardStateLabel(state: context.state, tint: tint)
                        .padding(.leading, Self.cornerInset)
                }
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    CardTime(state: context.state, tint: tint, size: 17)
                        .padding(.trailing, Self.cornerInset)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CardBody(state: context.state, tint: tint,
                             printerId: context.attributes.printerId)
                        .padding(.horizontal, Self.cornerInset)
                }
            } compactLeading: {
                // The BRAND mark, tinted — not `state.symbol`. The design is explicit that the
                // preview is "dropped entirely in the compact island where only a tinted glyph fits",
                // and that the glyph is the nozzle; an SF Symbol here made the app's own island slot
                // look like any other app's. A dry cycle gets the spool, because in minimal and
                // compact the silhouette plus the tint is the entire message and the two must not be
                // confusable.
                IslandProgressMark(state: context.state, tint: tint)
            } compactTrailing: {
                // Drying cards pin progress to 0, so a percentage says nothing about them — they get
                // the countdown instead. Resolved once so the visibility check and the text that
                // follows it read the same clock.
                let countdown = context.state.countdown()
                if context.state.dry == true, countdown != .hidden {
                    // The FINISH TIME, same as the print slot — not the ticking duration it used
                    // to be. A dry cycle runs four to twelve hours, and `12:08:32` wants 59pt of a
                    // 44pt slot: past ten hours it truncated to `12:08:…` even at the minimum
                    // scale, which `LiveActivityRenderTests` measures. A clock is five characters
                    // whatever the duration, stays correct without a push, and answers what a
                    // glance at this slot asks. `DryUnitRows` keeps the duration because it has
                    // the room; this slot does not.
                    CountdownSlot(
                        countdown: countdown,
                        font: .system(size: 13, weight: .semibold).monospacedDigit(),
                        maxWidth: 58,
                        compact: true,
                        style: .finishClock
                    )
                    .foregroundStyle(tint)
                } else if countdown != .hidden {
                    // The finish time, not the percentage. A number that only moves once every few
                    // minutes tells you nothing at a glance; "when will it be done" is the reason
                    // anyone looks at this slot at all. Progress is still on the expanded card.
                    CountdownSlot(
                        countdown: countdown,
                        font: .system(size: 13, weight: .semibold).monospacedDigit(),
                        maxWidth: 58,
                        compact: true,
                        style: .finishClock
                    )
                    .foregroundStyle(tint)
                } else {
                    Text("\(context.state.progress)%")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(tint)
                }
            } minimal: {
                IslandProgressMark(state: context.state, tint: tint)
            }
            .keylineTint(tint)
            // No contentMargins on the compact slots. live-activities.md:180 is explicit — "Keep
            // content as narrow as possible and ensure it's snug against the TrueDepth camera …
            // don't add padding between content and the TrueDepth camera." Sizing the ring to the
            // slot is the fix; padding it away from the cutout is the thing the guideline forbids.
        }
    }
}

/// The state word (and which printer), the top-left of both presentations.
private struct CardStateLabel: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    /// Off on the island, where the camera leaves room for the state word alone.
    var showsPrinter: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(state.stateLabel)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            if showsPrinter, !state.printerName.isEmpty {
                Text(state.printerName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        // Two lines on the island: the label can be a printer STAGE ("Calibrating extrusion flow"),
        // at the start of a print above all, and there is about 95 pt beside the camera.
        .lineLimit(showsPrinter ? 1 : 2)
        .minimumScaleFactor(0.75)
    }
}

/// The answer, top-right of both presentations.
///
/// A print has an appointment ("come back at 21:47"), so it shows a clock, the same one the compact
/// island shows. A dry cycle has a length ("another 5h 44m"), so it shows the time left.
private struct CardTime: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    let size: CGFloat

    var body: some View {
        CountdownSlot(
            countdown: state.countdown(),
            font: .system(size: size, weight: .semibold).monospacedDigit(),
            maxWidth: 92,
            style: state.dry == true ? .remaining : .finishClock
        )
        .foregroundStyle(state.dry == true ? AnyShapeStyle(tint) : AnyShapeStyle(.primary))
    }
}

/// Everything below the state and the time, shared by the lock-screen card and the expanded island.
///
/// One view, so the two presentations cannot drift: they used to be two layouts, and each had its
/// own way of being wrong. The readings get the FULL width. They sat in the card's middle column
/// once, a third of it, where they wrapped to three lines and the name lost its middle.
private struct CardBody: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    let printerId: Int

    private var riding: Bool { ExtrusionRider.rides(tintHex: state.tint, finished: state.finished) }

    var body: some View {
        if let rows = state.dryUnits, !rows.isEmpty {
            DryUnitRows(rows: rows, tint: tint)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    CardTile(state: state, tint: tint, printerId: printerId)
                    VStack(alignment: .leading, spacing: state.dry == true ? 4 : 0) {
                        if !state.name.isEmpty {
                            // The headline: WHAT is being printed. live-activities.md:94, "Use
                            // large, heavier-weight text".
                            Text(state.name)
                                .font(.system(size: 16, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .truncationMode(.middle)
                                .foregroundStyle(.primary)
                        }
                        if state.dry == true {
                            DryReadout(state: state, tint: tint)
                        } else {
                            ExtrusionBar(
                                progress: Double(state.progress) / 100,
                                tint: tint,
                                riding: riding,
                                barHeight: 7,
                                glyphSize: CGSize(width: 18, height: 24),
                                // The glyph's whole height above the bar (24, less the 6 it sinks
                                // into it), so the nozzle never reaches the name.
                                headroom: 23
                            ) { NozzleMark(bead: tint) }
                            // A bar with no nozzle claims no headroom, and would touch the name.
                            .padding(.top, riding ? 0 : 8)
                        }
                    }
                }
                if state.dry != true { readings }
            }
        }
    }

    /// One line when the readings fit, two when they do not. Never truncated: a clipped "L 148°→…"
    /// drops the target, and the target is the number that answers "how long".
    ///
    /// Two lines leave no room for "Up next": with it the card passes the 160 pt the system allows
    /// and loses its bottom. They only happen while everything is heating, so it waits.
    @ViewBuilder private var readings: some View {
        let temps = TempsRow(state: state, tint: tint)
        if temps.hasAny {
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        layers
                        temps
                        Spacer(minLength: 0)
                        percent
                    }
                    upNext
                }
                VStack(alignment: .leading, spacing: 3) {
                    counters
                    temps
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                counters
                upNext
            }
        }
    }

    /// Takes the width it is given rather than asking for its own: inside `ViewThatFits` a long name
    /// would otherwise be what decides whether the readings fit.
    @ViewBuilder private var upNext: some View {
        if state.queueCount > 0, !state.nextName.isEmpty {
            Text(verbatim: "Up next · \(state.nextName)")
                .font(.system(size: 11))
                .lineLimit(1)
                .foregroundStyle(.secondary)
                .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var counters: some View {
        if hasCounters {
            HStack {
                layers
                Spacer()
                percent
            }
        }
    }

    /// Absent until the printer knows its layer count: a print starts out reporting `0/0`.
    @ViewBuilder private var layers: some View {
        if state.totalLayers > 0 { counter("Layer \(state.layer)/\(state.totalLayers)") }
    }

    /// Absent with the layer count until something has printed: "0%" on a line of its own said
    /// nothing the empty bar does not.
    @ViewBuilder private var percent: some View {
        if hasCounters { counter("\(state.progress)%") }
    }

    private var hasCounters: Bool { state.totalLayers > 0 || state.progress > 0 }

    /// `LocalizedStringKey`, not `String`: it groups an interpolated `Int`, "Layer 1,731/1,952".
    private func counter(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// The 48 pt tile: the plate render, else the state's symbol, else (drying) the spool.
///
/// The fallback is NOT the nozzle. The nozzle already rides the bar, and at 0 % the two stood side
/// by side. A print has no plate image until the app has fetched one, so this is what every print
/// starts with.
private struct CardTile: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    let printerId: Int

    static let side: CGFloat = 48

    var body: some View {
        if state.dry == true {
            Self.framed(SpoolGlyph(size: 26, tint: tint), ground: tint.opacity(0.14))
        } else if let image = Self.loadImage(
            LiveActivityArt.plateURI(printerId: printerId, jobName: state.name,
                                     plate: state.plate, archiveId: state.archiveId,
                                     carried: state.modelUri)) {
            Self.plate(image)
        } else {
            Self.framed(
                Image(systemName: state.symbol).font(.system(size: 22)).foregroundStyle(tint),
                ground: tint.opacity(0.14))
        }
    }

    /// FIT, not fill: a plate render is square, and anything that is not must letterbox rather than
    /// lose its edges. `LiveActivityRenderTests` checks it with a tall image.
    static func plate(_ image: UIImage) -> some View {
        framed(Image(uiImage: image).resizable().scaledToFit(),
               ground: Color(red: 0.075, green: 0.082, blue: 0.090))
    }

    private static func framed(_ content: some View, ground: Color) -> some View {
        content
            .frame(width: side, height: side)
            .background(ground)
            .modifier(PreviewTile())
    }

    static func loadImage(_ uri: String) -> UIImage? {
        guard !uri.isEmpty, let url = URL(string: uri), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

/// The island mark with the print's progress drawn around it.
///
/// The slot is ~17 pt and already spends all of it on a glyph that never changes, so the ring is the
/// only way to get progress into it without shrinking the mark to nothing. It replaces no text: the
/// trailing slot still carries the finish time, which answers a different question.
///
/// A drying cycle gets the plain mark. Those pin `progress` to 0 for their whole run, so a ring
/// would sit empty and read as a stalled print — the countdown in the trailing slot is their answer.
private struct IslandProgressMark: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color

    private var fraction: Double {
        min(max(Double(state.progress) / 100, 0), 1)
    }

    var body: some View {
        if state.dry == true {
            IslandMark(state: state, tint: tint, size: 17)
        } else {
            // 17 TOTAL, the size the plain mark occupied. The ring was added at 22 and the compact
            // slot does not scroll or shrink its content — it clips it, against the sensor cutout.
            // The ring has to fit inside the old footprint, so the glyph gives up the 2pt the stroke
            // needs rather than the slot growing.
            //
            // `.inset(by: 1)` is what actually makes it fit. A stroke is CENTRED on the path, so a
            // 2pt stroke on a circle that fills a 17pt frame paints from 16pt to 18pt across —
            // half of it outside the frame — and the island clipped that outer point off, leaving
            // the leading arc sliced flat on a real phone. The frame measured 17 and was; the
            // paint was 19. Insetting by half the line width puts the whole stroke inside, which
            // `LiveActivityRenderTests` now checks by reading pixels rather than frames.
            IslandMark(state: state, tint: tint, size: 10)
                .frame(width: 17, height: 17)
                .background {
                    ZStack {
                        Circle()
                            .inset(by: 1)
                            .stroke(tint.opacity(0.28), lineWidth: 2)
                        Circle()
                            .inset(by: 1)
                            // A hair of arc at 0 %, so the ring reads as "started" rather than as a
                            // missing element on the first frames of a print.
                            .trim(from: 0, to: max(fraction, 0.02))
                            .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
        }
    }
}

/// The tinted brand mark for the island's small slots — nozzle for a print, spool for a dry cycle.
private struct IslandMark: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    let size: CGFloat

    var body: some View {
        if state.dry == true {
            SpoolGlyph(size: size, tint: tint)
        } else {
            TintedNozzle(tint: tint, size: size)
        }
    }
}

/// The one place a countdown is rendered, shared by the lock-screen card, the expanded Dynamic
/// Island and the compact one.
///
/// It exists so no site can reintroduce `Date()...eta`: that range inverts as soon as the ETA passes
/// and `...` traps, taking the widget process — and therefore the whole Live Activity — with it. See
/// `LiveActivityCountdown`.
private struct CountdownSlot: View {
    let countdown: LiveActivityCountdown
    let font: Font
    let maxWidth: CGFloat
    /// The compact island slot is too narrow for the word, so it gets the short label.
    var compact: Bool = false
    /// Duration or wall-clock finish. See `LiveActivityCountdown.Style` for why the small slots
    /// differ from the roomy ones.
    var style: LiveActivityCountdown.Style = .remaining

    var body: some View {
        switch countdown {
        case .ticking(let range):
            switch style {
            case .remaining:
                text(Text(timerInterval: range, countsDown: true))
            case .finishClock:
                // `range.upperBound` IS the ETA — `countdown()` builds `now...eta`. Rendered with
                // `style: .time` so it follows the phone's 12/24-hour setting rather than a format
                // this widget picks, and so it needs no push to stay correct.
                text(Text(range.upperBound, style: .time))
            }
        case .overdue:
            // `0:00` reads as a countdown run out — beside a CLOCK it reads as midnight, so the
            // finish-time slots get a word instead.
            text(Text(
                !compact ? LiveActivityCountdown.overdueLabel
                    : style == .finishClock ? LiveActivityCountdown.overdueLabelClock
                    : LiveActivityCountdown.overdueLabelCompact))
        case .hidden:
            EmptyView()
        }
    }

    private func text(_ label: Text) -> some View {
        label
            .font(font)
            // One line, always. `maxWidth` caps how wide the slot may get, not how narrow it may be
            // squeezed, so in a contested layout a countdown wrapped into stacked fragments — "1:35:45"
            // as three lines. A time that does not fit should shrink, not stack.
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: maxWidth, alignment: .trailing)
    }
}

/// The full card on the lock screen.
private struct LockScreenCard: View {
    let state: PrintActivityAttributes.ContentState
    /// From the ACTIVITY'S ATTRIBUTES, which a push cannot replace — see `LiveActivityArt.plateURI`.
    let printerId: Int

    private var tint: Color { Color(hexString: state.tint) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                CardStateLabel(state: state, tint: tint, showsPrinter: true)
                Spacer(minLength: 8)
                CardTime(state: state, tint: tint, size: 20)
                    .fixedSize()
            }
            CardBody(state: state, tint: tint, printerId: printerId)
        }
        // live-activities.md:195, "The standard layout margin … is 14 points."
        .padding(14)
    }
}

/// `N 148°→220°  B 55°→60°`, shared by the lock-screen card and the expanded island.
///
/// One view rather than two, because the island's numbers used to be missing entirely and the fix
/// for that must not become a second copy that drifts from the card's. Apple's own guidance for the
/// Lock Screen presentation is to "use a layout similar to the expanded presentation"
/// (HIG, Live Activities → Lock Screen), so the two surfaces disagreeing about what a print shows
/// was a defect rather than a choice.
private struct TempsRow: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color
    var size: CGFloat = 11

    /// Nothing to say when every reading is zero — an offline or idle card. Apple asks for the
    /// height to shrink when there is less to show, so this returning empty is load-bearing rather
    /// than tidy: it is what keeps the expanded island short in the states that have no numbers.
    var hasAny: Bool {
        state.nozzle > 0 || state.nozzleTarget > 0 || state.bed > 0 || state.bedTarget > 0
            || state.nozzle2 > 0 || state.nozzle2Target > 0 || state.chamber != nil
    }

    /// The heads, in position order. `nil` chamber is the printer having no chamber, not a chamber
    /// reading 0°, so an open-frame machine renders three pairs and not a fourth one lying about a
    /// chamber it does not have.
    @ViewBuilder private var heads: some View {
        if state.hasNozzle2 {
            pair("L", state.nozzle, state.nozzleTarget, active: state.activeNozzle == 0)
            pair("R", state.nozzle2, state.nozzle2Target, active: state.activeNozzle == 1)
        } else {
            pair("N", state.nozzle, state.nozzleTarget, active: true)
        }
    }

    @ViewBuilder private var vessels: some View {
        pair("B", state.bed, state.bedTarget, active: false)
        if let chamber = state.chamber {
            pair("C", chamber, state.chamberTarget ?? 0, active: false)
        }
    }

    var body: some View {
        // One row where it fits the width it is GIVEN, two where it does not. Truncation is the one
        // outcome that must never happen: it drops the target.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                heads
                vessels
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) { heads }
                HStack(spacing: 8) { vessels }
            }
        }
        // Each PAIR stays on one line — a reading broken across lines is unreadable. The row as a
        // whole is free to become two, which is what `ViewThatFits` above decides.
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// `N 148°→220°` while a target is being chased, `N 220°` once it is reached. The target was
    /// accepted and dropped once, so a heating card said nothing about what it was heating TO —
    /// which on the one card that exists to answer "how long" is the number that answers it.
    private func pair(_ label: String, _ now: Int, _ target: Int, active: Bool) -> some View {
        Text(target > 0 && target != now ? "\(label) \(now)°→\(target)°" : "\(label) \(now)°")
            .font(.system(size: size, weight: active ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(active ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
    }
}

/// Every rung of the leading ladder is a TILE — same corner, same hairline. Without it the fallback
/// steps read as a picture that failed to load rather than as the slot's own state.
private struct PreviewTile: ViewModifier {
    var radius: CGFloat = 10

    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12))
            )
    }
}

/// The aggregate card's body: one line per drying unit.
///
/// Replaces `DryReadout`'s two big numbers, because at three units those numbers belong to three
/// different machines and stacking them says nothing about which. A row per unit, sorted soonest
/// first, is the only layout that answers "which one finishes next".
private struct DryUnitRows: View {
    let rows: [PrintActivityAttributes.DryUnitState]
    let tint: Color

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                if row.id != rows.first?.id {
                    Divider().overlay(Color.white.opacity(0.08))
                }
                HStack(spacing: 8) {
                    // Fixed column, so the labels line up rather than shifting with filament names.
                    Text(row.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tint)
                        .frame(width: 52, alignment: .leading)
                    Text(row.filament)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                    Text("\(row.temp)°→\(row.target)°")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("\(row.humidity)%")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text(Self.short(row.minutesLeft))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .trailing)
                }
                .padding(.vertical, 3)
            }
        }
    }

    /// `5h 44m`, or `44m` under the hour. A duration, never a clock — a dry cycle has no appointment.
    static func short(_ minutes: Int) -> String {
        let m = max(0, minutes)
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}

/// Drying cards trade progress for the two numbers that actually tell the story: interior
/// temperature climbing and humidity falling. The countdown ticks client-side.
private struct DryReadout: View {
    let state: PrintActivityAttributes.ContentState
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            reading("TEMP", value: "\(state.amsTemp ?? 0)°", target: (state.amsTarget ?? 0) > 0 ? "→ \(state.amsTarget ?? 0)°" : nil)
            reading("HUMIDITY", value: "\(state.humidity ?? 0)%", target: nil)
            Spacer()
        }
    }

    private func reading(_ label: String, value: String, target: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint)
                if let target {
                    Text(target)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

extension Color {
    /// Parses the `#RRGGBB` strings the content state carries. These come off the wire from Trellis,
    /// so an unparseable value falls back to grey rather than crashing the widget.
    init(hexString: String) {
        let hex = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else {
            self = .gray
            return
        }
        self.init(
            .sRGB,
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }
}
#if DEBUG
/// Renderable handles on the card's private views, for `LiveActivityRenderTests`.
///
/// These views are `private` and must stay that way — they are the widget's internals, not API. The
/// harness lives in this file for that reason alone. Rendering them directly covers every state in
/// seconds. It does NOT show what the system does to the regions (its margins, its corner mask): for
/// that, run a real Live Activity in the Simulator — AGENT-REFERENCE.md, "RENDER a card layout".
enum LiveActivityShots {
    /// The expanded Dynamic Island's bottom region.
    static func islandBottom(_ state: PrintActivityAttributes.ContentState) -> some View {
        CardBody(state: state, tint: Color(hexString: state.tint), printerId: 2)
            .padding(.horizontal, PrintActivityWidget.cornerInset)
            .environment(\.colorScheme, .dark)
    }

    /// The lock-screen card, whole.
    static func lockScreen(_ state: PrintActivityAttributes.ContentState, printerId: Int = 2) -> some View {
        LockScreenCard(state: state, printerId: printerId)
            .environment(\.colorScheme, .dark)
    }

    /// Just the temperature row, for measuring it against a width on its own.
    static func temps(_ state: PrintActivityAttributes.ContentState) -> some View {
        TempsRow(state: state, tint: Color(hexString: state.tint))
            .environment(\.colorScheme, .dark)
    }

    /// The compact-leading / minimal mark: the tinted glyph in its progress ring.
    static func compactMark(_ state: PrintActivityAttributes.ContentState) -> some View {
        IslandProgressMark(state: state, tint: Color(hexString: state.tint))
            .environment(\.colorScheme, .dark)
    }

    /// A countdown slot, exactly as one of the island regions configures it.
    static func countdown(_ countdown: LiveActivityCountdown, font: Font, maxWidth: CGFloat,
                          compact: Bool = false, style: LiveActivityCountdown.Style = .remaining,
                          tint: String = LAColors.running) -> some View {
        CountdownSlot(countdown: countdown, font: font, maxWidth: maxWidth, compact: compact, style: style)
            .foregroundStyle(Color(hexString: tint))
            .environment(\.colorScheme, .dark)
    }

    /// The tile over an image supplied directly: the App Group is out of a test's reach.
    static func plateTile(_ image: UIImage) -> some View { CardTile.plate(image) }

    /// A single-unit drying card's readout.
    static func dryReadout(_ state: PrintActivityAttributes.ContentState) -> some View {
        DryReadout(state: state, tint: Color(hexString: state.tint))
            .environment(\.colorScheme, .dark)
    }

    /// The aggregate drying card's rows.
    static func dryUnitRows(_ rows: [PrintActivityAttributes.DryUnitState],
                            tint: String = LAColors.drying) -> some View {
        DryUnitRows(rows: rows, tint: Color(hexString: tint))
            .environment(\.colorScheme, .dark)
    }

    /// True when this state has temperatures to show at all — mirrors `TempsRow.hasAny`.
    static func hasTemps(_ state: PrintActivityAttributes.ContentState) -> Bool {
        TempsRow(state: state, tint: .green).hasAny
    }
}
#endif

#endif
