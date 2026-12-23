// OscarWeather's SwiftUI APIs: announcements it posts to VoiceOver, a list section with no top
// margin, a font scaled by a factor, a grey canvas fill, keyframes written bare in a
// `keyframeAnimator`, a widget configuration intent with no perform(), a chart's initial scroll
// position and the signature it keeps as `[[CGPoint]]` JSON.
import Testing
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import SwiftUIWebCore
import WebGraphics

@Suite struct GeometryCodingTests {
    @Test func pointsSizesAndRectanglesCodeAsFoundationsArrays() throws {
        let strokes = [[CGPoint(x: 1.5, y: 2), CGPoint(x: -3, y: 0.25)], []]
        let data = try JSONEncoder().encode(strokes)
        #expect(try JSONDecoder().decode([[CGPoint]].self, from: data) == strokes)
        #expect(try JSONDecoder().decode(CGPoint.self, from: Data("[4,5]".utf8)) == CGPoint(x: 4, y: 5))
        #expect(try JSONDecoder().decode(CGSize.self, from: Data("[6,7]".utf8)) == CGSize(width: 6, height: 7))
        #expect(try JSONDecoder().decode(CGRect.self, from: Data("[[1,2],[3,4]]".utf8)) == CGRect(x: 1, y: 2, width: 3, height: 4))
        let rect = CGRect(x: 10, y: 20, width: 30, height: 40)
        #expect(try JSONDecoder().decode(CGRect.self, from: JSONEncoder().encode(rect)) == rect)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(CGPoint.self, from: Data("[1]".utf8)) }
    }
}

#if !os(WASI)
import AppIntents
import Charts
import SwiftUIWebHeadless

private struct CityIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "City" }
}

@Suite @MainActor struct OscarWeatherSwiftUITests {
    @Test func postedNotificationsReachTheHostInOrder() {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.mount(Text("Voucher"))
        runtime.layout(in: CGSize(width: 200, height: 100))
        _ = runtime.takeAccessibilityEvents()
        AccessibilityNotification.Announcement("Invalid code").post()
        AccessibilityNotification.LayoutChanged().post()
        AccessibilityNotification.ScreenChanged().post()
        AccessibilityNotification.PageScrolled("Page 2 of 5").post()
        AccessibilityNotification.Announcement(AttributedString("Redeemed")).post()
        #expect(runtime.takeAccessibilityEvents() == [.announce("Invalid code"), .layoutChanged, .screenChanged, .announce("Page 2 of 5"), .announce("Redeemed")])
        #expect(runtime.takeAccessibilityEvents().isEmpty)

        // The same words at different speech priorities reach the host apart (review issue 490).
        var urgent = AttributedString("Camera active")
        urgent[_AccessibilitySpeechAnnouncementPriorityAttribute.self] = .high
        var quiet = AttributedString("Camera active")
        quiet[_AccessibilitySpeechAnnouncementPriorityAttribute.self] = .low
        AccessibilityNotification.Announcement(urgent).post()
        AccessibilityNotification.Announcement(AttributedString("Camera active")).post()
        AccessibilityNotification.Announcement(quiet).post()
        AccessibilityNotification.Announcement(NSAttributedString(string: "Camera active", attributes: [
            NSAttributedString.Key("UIAccessibilitySpeechAttributeAnnouncementPriority"): _AccessibilitySpeechAnnouncementPriorityAttribute.Priority.high,
        ])).post()
        #expect(runtime.takeAccessibilityEvents() == [.urgentAnnouncement("Camera active"), .announce("Camera active"),
                                                      .quietAnnouncement("Camera active"), .urgentAnnouncement("Camera active")])
        #if !canImport(Darwin)
        // Apps name the attribute by its key path (Apple's own scope declares it on Darwin).
        var named = AttributedString("Recording")
        named.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(named).post()
        #expect(runtime.takeAccessibilityEvents() == [.urgentAnnouncement("Recording")])
        #endif
    }

    @Test func aScaledFontMultipliesItsSize() {
        #expect(Font.system(size: 10).scaled(by: 2).resolve(profile: .iOS).size == 20)
        #expect(Font.system(size: 10).scaled(by: 2).scaled(by: 1.5).resolve(profile: .iOS).size == 30)
        let body = Font.body.resolve(profile: .iOS)
        let scaled = Font.body.scaled(by: 1.5).resolve(profile: .iOS)
        #expect(scaled.size == body.size * 1.5 && scaled.textStyle == nil)
        #expect(Font.body.scaled(by: 1).resolve(profile: .iOS) == body)
    }

    @Test func aGreyShadingIsThatWhite() {
        guard case .color(let grey) = GraphicsContext.Shading.color(white: 0.5, opacity: 0.8).kind else { Issue.record("not a colour"); return }
        #expect(grey == Color(.sRGB, white: 0.5, opacity: 0.8))
        guard case .color(let red) = GraphicsContext.Shading.color(.displayP3, red: 1, green: 0, blue: 0).kind else { Issue.record("not a colour"); return }
        // The shading's own colour-space form reads Display P3 components as linear ones (color/spaces).
        #expect(red == Color(.sRGBLinear, red: 1, green: 0, blue: 0))
    }

    @Test func bareKeyframesRunOneAfterAnother() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(0.2, duration: 0.08)
            LinearKeyframe(1.0, duration: 0.12)
            SpringKeyframe(0.5, duration: 0.3)
        }
        #expect(abs(timeline.duration - 0.5) < 1e-9)
        #expect(abs(timeline.value(time: 0.04) - 0.1) < 1e-9)
        #expect(abs(timeline.value(time: 0.08) - 0.2) < 1e-9)
        #expect(abs(timeline.value(time: 0.14) - 0.6) < 1e-9)
        #expect(timeline.value(time: 1) == 0.5)
        // A for loop of bare keyframes runs them in turn too.
        let steps = KeyframeTimeline(initialValue: 0.0) {
            for step in 1...4 { LinearKeyframe(Double(step), duration: 1) }
        }
        #expect(steps.duration == 4 && abs(steps.value(time: 2.5) - 2.5) < 1e-9)
    }

    @Test func aWidgetConfigurationIntentPerformsNothingByDefault() async throws {
        _ = try await CityIntent().perform()
        _ = Chart { LineMark(x: .value("Hour", 1), y: .value("Rain", 2)) }
            .chartScrollPosition(initialX: 1)
            .chartScrollPosition(initialY: 2.0)
    }

    private func rowFrames(first: CGFloat?, second: CGFloat?) throws -> (CGRect, CGRect) {
        struct Screen: View {
            let first: CGFloat?, second: CGFloat?
            var body: some View {
                List {
                    Section { Text("Alpha") }.listSectionMargins(.top, first)
                    Section { Text("Beta") }.listSectionMargins(.top, second)
                }
                .listStyle(.insetGrouped)
            }
        }
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = IOSToolbarEnvironmentTests.ProportionalTextEngine()
        runtime.mount(Screen(first: first, second: second))
        runtime.layout(in: CGSize(width: 375, height: 667))
        let tree = runtime.semanticsTree()
        let alpha = try #require(tree.first { $0.label == "Alpha" }).frame
        let beta = try #require(tree.first { $0.label == "Beta" }).frame
        return (alpha, beta)
    }

    @Test func aSectionsTopMarginIsTheGapAboveIt() throws {
        let (alpha, beta) = try rowFrames(first: nil, second: nil)
        let (flushAlpha, flushBeta) = try rowFrames(first: 0, second: 10)
        let (lowAlpha, farBeta) = try rowFrames(first: 20, second: 60)
        // Frames are laid out in floating point, so compare within a hair.
        #expect(abs((lowAlpha.minY - flushAlpha.minY) - 20) < 1e-6)
        #expect(abs((farBeta.minY - lowAlpha.minY) - (flushBeta.minY - flushAlpha.minY) - 50) < 1e-6)
        #expect(flushAlpha.minY < alpha.minY && beta.minY > alpha.minY)
    }
}
#endif
