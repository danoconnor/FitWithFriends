//
//  FWFComponents.swift
//  FitWithFriends
//
//  The pieces every screen is built from: text sizes, cards, rows, buttons and the frames for
//  pages (pushed, with a back arrow) and tasks (sheets, with an X).
//

import SwiftUI

// MARK: - Text

/// The text sizes of the app. Names, headlines and big numbers are rounded; everything else is the
/// standard system font. All of them follow the text size setting.
enum FWFTextStyle {
    case caption      // 13
    case detail       // 15
    case body         // 17
    case heading      // 20
    case name         // 23
    case title        // 30
    case display      // 34
    case hero         // 44
    case place        // 58

    fileprivate var size: CGFloat {
        switch self {
        case .caption: return 13
        case .detail: return 15
        case .body: return 17
        case .heading: return 20
        case .name: return 23
        case .title: return 30
        case .display: return 34
        case .hero: return 44
        case .place: return 58
        }
    }

    fileprivate var defaultWeight: Font.Weight {
        switch self {
        case .caption, .detail, .body: return .regular
        default: return .bold
        }
    }

    fileprivate var design: Font.Design {
        switch self {
        case .caption, .detail, .body: return .default
        default: return .rounded
        }
    }

    fileprivate var textStyle: Font.TextStyle {
        switch self {
        case .caption: return .footnote
        case .detail: return .subheadline
        case .body: return .body
        case .heading: return .title3
        case .name: return .title2
        case .title: return .title
        case .display, .hero, .place: return .largeTitle
        }
    }
}

extension View {
    func fwfFont(_ style: FWFTextStyle, weight: Font.Weight? = nil) -> some View {
        fwfScaledFont(size: style.size,
                      weight: weight ?? style.defaultWeight,
                      design: style.design,
                      relativeTo: style.textStyle)
    }
}

/// A headline whose second line is blue, like "Close rings. / Beat your friends."
struct FWFHeadline: View {
    let first: LocalizedStringResource
    let second: LocalizedStringResource
    var style: FWFTextStyle = .display
    var alignment: TextAlignment = .leading

    var body: some View {
        (Text(first).foregroundStyle(Color("Ink")) + Text(verbatim: "\n") + Text(second).foregroundStyle(Color("Brand")))
            .fwfFont(style)
            .multilineTextAlignment(alignment)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(first) + Text(verbatim: " ") + Text(second))
            .accessibilityAddTraits(.isHeader)
    }
}

extension AttributedString {
    /// The app's own words with the ones between ** in another color: "Make this **actually** competitive."
    init(localized resource: LocalizedStringResource, emphasis: Color, isBold: Bool = false) {
        self.init(localized: resource)
        for run in runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            self[run.range].foregroundColor = emphasis
            if !isBold { self[run.range].inlinePresentationIntent = nil }
        }
    }
}

// MARK: - Layout helpers

/// Side by side, or stacked when the text is very large.
struct FWFAdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var verticalAlignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    var stackedSpacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: stackedSpacing) { content }
                // A spacer that pushes things apart in the row must not do it up and down
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: verticalAlignment, spacing: spacing) { content }
        }
    }
}

struct FWFDivider: View {
    var inset: CGFloat = 0
    var color: Color = Color("Border")

    var body: some View {
        Rectangle().fill(color).frame(height: 1).padding(.leading, inset)
    }
}

// MARK: - Cards

struct FWFCardModifier: ViewModifier {
    var padding: CGFloat = 20
    var cornerRadius: CGFloat = 24

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background(Color("Surface"))
            .clipShape(shape)
            .overlay {
                // Shadows don't show on a dark page, so the edge gets a thin line instead
                if colorScheme == .dark { shape.strokeBorder(.white.opacity(0.07), lineWidth: 1) }
            }
            .shadow(color: Color(rgb: 0x16181D, opacity: colorScheme == .dark ? 0 : 0.09), radius: 2, y: 1)
    }
}

extension View {
    func fwfCard(padding: CGFloat = 20, cornerRadius: CGFloat = 24) -> some View {
        modifier(FWFCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    /// The blue card that holds a race.
    func fwfBlueCard(_ gradient: LinearGradient = FWFPalette.raceGradient, cornerRadius: CGFloat = 24) -> some View {
        foregroundStyle(.white)
            .background(gradient)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Rows in one card, with a thin line between them.
struct FWFGroup<Content: View>: View {
    /// Where the lines start, to line up with the rows' text.
    var dividerInset: CGFloat = 74
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { FWFDivider(inset: dividerInset) }
                    row
                }
            }
        }
        .fwfCard(padding: 0)
    }
}

struct FWFSectionHeader<Trailing: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let trailing: Trailing

    init(_ title: LocalizedStringResource, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        FWFAdaptiveStack(verticalAlignment: .firstTextBaseline) {
            Text(title)
                .fwfFont(.heading, weight: .semibold)
                .foregroundStyle(Color("Ink"))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, 10)
    }
}

/// A row in a card: something on the left, a title over a line of detail, something on the right.
/// The text is often a name or a date, so the app's own words need `String(localized:)`.
struct FWFRow<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    var subtitle: String?
    /// Competition names are rounded and a little larger than other titles.
    var isName = false
    var showsChevron = false
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    init(_ title: String,
         subtitle: String? = nil,
         isName: Bool = false,
         showsChevron: Bool = false,
         // No default, so a single closure is always what goes on the left
         @ViewBuilder leading: () -> Leading,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.isName = isName
        self.showsChevron = showsChevron
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 14) {
            FWFAdaptiveStack(spacing: 14) {
                leading
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .fwfFont(isName ? .heading : .body, weight: isName ? .bold : .semibold)
                        .foregroundStyle(Color("Ink"))
                    if let subtitle {
                        Text(subtitle)
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            if showsChevron {
                FWFChevron()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }
}

struct FWFChevron: View {
    var color: Color = Color("InkMute")

    var body: some View {
        Image(systemName: "chevron.right")
            .fwfScaledFont(size: 14, weight: .semibold)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// An icon on a soft blue tile or circle.
struct FWFIconTile: View {
    let icon: String
    var size: CGFloat = 40
    var isCircle = false
    var tint: Color = Color("Brand")
    var background: Color = Color("BrandSoft")

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: isCircle ? size / 2 : 14, style: .continuous).fill(background))
            .accessibilityHidden(true)
    }
}

/// A place in a list. The first three are on a medal.
struct FWFMedal: View {
    let place: Int
    /// The size of the circle at the standard text size.
    var size: CGFloat = 28
    /// "1st" rather than "1"
    var showsOrdinal = false

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    private var diameter: CGFloat { size * min(scale, 2) }

    var body: some View {
        Text(verbatim: showsOrdinal ? Standings.ordinal(place) : "\(place)")
            .font(.system(size: diameter * (showsOrdinal ? 0.36 : 0.52), weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(FWFPalette.medal(for: place) == nil ? Color("InkSoft") : FWFPalette.medalInk)
            .padding(.horizontal, diameter * 0.08)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(FWFPalette.medal(for: place) ?? (showsOrdinal ? Color("SurfaceAlt") : .clear)))
            .accessibilityLabel(Standings.ordinal(place))
    }
}

struct FWFProChip: View {
    var text: LocalizedStringResource = "Pro"

    var body: some View {
        Text(text)
            .fwfFont(.caption, weight: .semibold)
            .foregroundStyle(Color("Pro"))
            .padding(.horizontal, 9)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color("ProSoft")))
            .fixedSize()
    }
}

/// A colored box for something that went wrong, or that the user needs to know before going on.
struct FWFNotice: View {
    enum Kind { case problem, pro, info }

    let title: LocalizedStringResource
    var message: LocalizedStringResource?
    var kind: Kind = .problem

    private var color: Color {
        switch kind {
        case .problem: return Color("Hot")
        case .pro: return Color("Pro")
        case .info: return Color("Ink")
        }
    }

    private var background: Color {
        switch kind {
        case .problem: return Color("HotSoft")
        case .pro: return Color("ProSoft")
        case .info: return Color("BrandSoft")
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if kind != .info {
                Image(systemName: kind == .problem ? "exclamationmark.circle" : "crown")
                    .fwfScaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fwfFont(.detail, weight: .semibold)
                    .foregroundStyle(color)
                if let message {
                    Text(message)
                        .fwfFont(.detail)
                        .foregroundStyle(Color("Ink"))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(background))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Choices

/// One choice out of a few, side by side: "3 days", "7 days"… Under each other when the text is too
/// large for that.
struct FWFSegments<Value: Hashable>: View {
    let options: [Value]
    /// Nil when none of them is chosen.
    let selection: Value?
    let title: (Value) -> String
    let onSelect: (Value) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { segments }
            VStack(spacing: 0) { segments }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color("SurfaceAlt")))
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: selection)
    }

    private var segments: some View {
        ForEach(options, id: \.self) { option in
            let isSelected = option == selection
            Button { onSelect(option) } label: {
                Text(title(option))
                    .fwfFont(.detail, weight: isSelected ? .semibold : .medium)
                    .foregroundStyle(Color(isSelected ? "Ink" : "InkSoft"))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color("Segment"))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selection", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// A round mark that's filled when chosen: a dot for one choice, a check for several.
struct FWFChoiceMark: View {
    enum Kind { case one, several }

    let isOn: Bool
    var kind: Kind = .one

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 25

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(FWFPalette.you)
                switch kind {
                case .one: Circle().fill(.white).frame(width: size * 0.38, height: size * 0.38)
                case .several: Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
                }
            } else {
                Circle().strokeBorder(Color("InkMute"), lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Stats

/// A number over what it counts.
struct FWFStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .fwfFont(.heading)
                .monospacedDigit()
                .foregroundStyle(Color("Ink"))
            Text(label)
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Buttons

struct FWFButtonStyle: ButtonStyle {
    enum Kind {
        /// The one thing to do on a screen.
        case filled
        /// Something else to do.
        case tinted
        /// White, on a blue card.
        case inverse
        /// Text alone.
        case plain
    }

    var kind: Kind = .filled
    /// Another color for the text, such as green when something worked.
    var foreground: Color?

    @Environment(\.isEnabled) private var isEnabled

    private var textColor: Color {
        if let foreground { return foreground }
        switch kind {
        case .filled: return .white
        case .tinted, .plain: return Color("Brand")
        case .inverse: return FWFPalette.deepBlue
        }
    }

    private var background: Color {
        switch kind {
        case .filled: return Color("BrandFill")
        case .tinted: return Color("BrandSoft")
        case .inverse: return .white
        case .plain: return .clear
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fwfFont(.body, weight: .semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(textColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: kind == .plain ? 44 : 52)
            .background(Capsule().fill(background))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}

/// A full-width button, which shows a spinner while it's busy.
struct FWFButton: View {
    let title: LocalizedStringResource
    var icon: String?
    var kind: FWFButtonStyle.Kind = .filled
    var isBusy = false
    let action: () -> Void

    init(_ title: LocalizedStringResource, icon: String? = nil, kind: FWFButtonStyle.Kind = .filled, isBusy: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.isBusy = isBusy
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy {
                    ProgressView().tint(kind == .filled ? .white : Color("Brand"))
                } else if let icon {
                    Image(systemName: icon)
                }
                Text(title).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(FWFButtonStyle(kind: kind))
        .disabled(isBusy)
    }
}

/// A small text button that still has a full-size touch area.
struct FWFTextButton: View {
    let title: LocalizedStringResource
    let action: () -> Void

    init(_ title: LocalizedStringResource, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .fwfFont(.detail, weight: .semibold)
                .foregroundStyle(Color("Brand"))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -12)
    }
}

struct FWFPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - Pages and sheets

enum FWFMetrics {
    static let pageMargin: CGFloat = 20
    /// Pages stay a comfortable width on iPad.
    static let maxPageWidth: CGFloat = 680
}

/// A pushed page that scrolls, with buttons that stay at the bottom if it has any. With very large
/// text they come after the rest instead, since they would cover most of the screen.
struct FWFPage<Content: View, Footer: View>: View {
    private let barTitle: LocalizedStringResource?
    private let content: Content
    private let footer: Footer

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    /// - Parameter barTitle: A title in the page's bar, which stays readable over what scrolls under it.
    init(barTitle: LocalizedStringResource? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.barTitle = barTitle
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        let pinsFooter = !dynamicTypeSize.isAccessibilitySize
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                content
                if !pinsFooter { footer }
            }
                .padding(.horizontal, FWFMetrics.pageMargin)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: FWFMetrics.maxPageWidth)
                .frame(maxWidth: .infinity)
        }
        .background(Color("Bg").ignoresSafeArea())
        .fwfFooter { if pinsFooter { footer } }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color("Bg"), for: .navigationBar)
        .toolbarBackground(barTitle != nil ? .visible : .hidden, for: .navigationBar)
        .navigationTitle(barTitle.map { Text($0) } ?? Text(verbatim: ""))
        // Otherwise the title turns white while a dark card is under the bar, even though the bar is light
        .toolbarColorScheme(barTitle != nil ? colorScheme : nil, for: .navigationBar)
        .modifier(SoftTopEdge())
    }
}

/// Fades what scrolls under the bar.
private struct SoftTopEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

/// The name of a page under its bar, and a line about it.
struct FWFPageTitle: View {
    let title: LocalizedStringResource
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fwfFont(.title)
                .foregroundStyle(Color("Ink"))
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .fwfFont(.detail)
                    .foregroundStyle(Color("InkSoft"))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A task that slides up: an X to close it, and its buttons at the bottom.
struct FWFTaskSheet<Content: View, Footer: View>: View {
    var title: LocalizedStringResource?
    let onClose: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(title: LocalizedStringResource? = nil,
         onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.title = title
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        NavigationStack {
            FWFPage(barTitle: title) { content } footer: { footer }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { FWFCloseButton(action: onClose) }
                }
        }
        .presentationCornerRadius(34)
    }
}

struct FWFCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").fontWeight(.semibold)
        }
        .tint(Color("Ink"))
        .accessibilityLabel("Close")
        .accessibilityIdentifier("closeButton")
    }
}

extension View {
    /// Buttons that stay at the bottom of the screen while the rest scrolls.
    func fwfFooter<Footer: View>(background: Color = Color("Bg"), @ViewBuilder _ footer: () -> Footer) -> some View {
        modifier(FWFFooterModifier(background: background, footer: footer()))
    }
}

private struct FWFFooterModifier<Footer: View>: ViewModifier {
    let background: Color
    let footer: Footer

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            // Without any buttons the page goes on to the bottom of the screen
            Group(subviews: footer) { buttons in
                if !buttons.isEmpty {
                    VStack(spacing: 10) { buttons }
                        .padding(.horizontal, FWFMetrics.pageMargin)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                        .frame(maxWidth: FWFMetrics.maxPageWidth)
                        .frame(maxWidth: .infinity)
                        .background(background.ignoresSafeArea(edges: .bottom))
                }
            }
        }
    }
}

// MARK: - Previews

#Preview("Race line") {
    let results = [("James", "Park", 950.0), ("Sarah", "Kim", 1220), ("Jordan", "Taylor", 1600), ("Marcus", "Johnson", 1745), ("Alice", "Chen", 1990)]
        .enumerated()
        .map { UserCompetitionPoints(userId: "user\($0)", firstName: $1.0, lastName: $1.1, total: $1.2, today: 20) }
    let standings = Standings(results: results, currentUserId: "user2", unit: .points)
    VStack(spacing: 20) {
        RaceLineView(line: RaceLine(standings: standings)).padding(20).fwfBlueCard()
        RaceLineView(line: RaceLine(standings: standings), style: .wideHero).padding(20).fwfBlueCard()
    }
    .padding(20)
}
