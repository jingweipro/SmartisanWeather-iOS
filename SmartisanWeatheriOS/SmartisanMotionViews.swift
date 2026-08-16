import SwiftUI
import UIKit

struct SmartisanCityPager<Content: View>: View {
    let count: Int
    @Binding var selection: Int
    @Binding var isLocked: Bool
    @ViewBuilder let content: (Int) -> Content

    @State private var dragOffset: CGFloat = 0
    @State private var horizontalGesture = false

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    content(index).frame(width: width)
                }
            }
            .offset(x: -CGFloat(selection) * width + dragOffset)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { value in
                        guard !isLocked else { return }
                        if !horizontalGesture {
                            horizontalGesture = abs(value.translation.width) > abs(value.translation.height)
                        }
                        guard horizontalGesture else { return }
                        let raw = value.translation.width
                        let atLeadingEdge = selection == 0 && raw > 0
                        let atTrailingEdge = selection == count - 1 && raw < 0
                        dragOffset = (atLeadingEdge || atTrailingEdge) ? resisted(raw, pageWidth: width) : raw
                    }
                    .onEnded { value in
                        guard !isLocked else { resetGesture(); return }
                        guard horizontalGesture else {
                            resetGesture()
                            return
                        }
                        let raw = value.translation.width
                        let projected = value.predictedEndTranslation.width
                        var next = selection
                        // The Android source uses a 60dp switch slot, with velocity allowed to finish the page.
                        if raw < -60 || projected < -width * 0.42 { next += 1 }
                        if raw > 60 || projected > width * 0.42 { next -= 1 }
                        next = min(max(0, next), max(0, count - 1))
                        withAnimation(SmartisanMotion.pager) {
                            selection = next
                            dragOffset = 0
                        }
                        horizontalGesture = false
                    }
            )
            .clipped()
        }
    }

    private func resisted(_ distance: CGFloat, pageWidth: CGFloat) -> CGFloat {
        let dragged = abs(distance) * 0.5
        let resistanceDistance = max(pageWidth, 100)
        let maxDrag = resistanceDistance * 2.5
        let resisted = maxDrag * (1 - pow(100, -dragged / resistanceDistance))
        return distance.sign == .minus ? -min(resisted, dragged) : min(resisted, dragged)
    }

    private func resetGesture() {
        withAnimation(SmartisanMotion.elasticRebound) { dragOffset = 0 }
        horizontalGesture = false
    }
}

struct RollingTemperatureDigits: View {
    let value: Int
    let unit: TemperatureUnit
    let refreshVersion: Int

    @State private var fromValue: Int
    @State private var renderedValue: Int
    @State private var renderedUnit: TemperatureUnit
    @State private var progress: CGFloat = 1
    @State private var shakeOffset: CGFloat = 0
    @State private var animationTask: Task<Void, Never>?

    init(value: Int, unit: TemperatureUnit, refreshVersion: Int) {
        self.value = value
        self.unit = unit
        self.refreshVersion = refreshVersion
        _fromValue = State(initialValue: value)
        _renderedValue = State(initialValue: value)
        _renderedUnit = State(initialValue: unit)
    }

    var body: some View {
        RollingTemperatureFrame(
            from: fromValue,
            to: renderedValue,
            progress: progress,
            unit: renderedUnit
        )
        .frame(height: 75, alignment: .top)
        .offset(y: shakeOffset)
        .clipped()
        .onChange(of: "\(value)-\(unit.rawValue)") { _, _ in animate(to: value, unit: unit) }
        .onChange(of: refreshVersion) { _, _ in
            if value == renderedValue { shake() }
        }
        .onDisappear { animationTask?.cancel() }
    }

    private func animate(to newValue: Int, unit newUnit: TemperatureUnit) {
        animationTask?.cancel()
        let isUnitChange = newUnit != renderedUnit
        guard newValue != renderedValue else {
            renderedUnit = newUnit
            shake()
            return
        }
        fromValue = renderedValue
        renderedValue = newValue
        renderedUnit = newUnit
        progress = 0
        withAnimation(isUnitChange ? SmartisanMotion.unit : SmartisanMotion.temperature) {
            progress = 1
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
    }

    private func shake() {
        animationTask?.cancel()
        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.125)) { shakeOffset = -5 }
            try? await Task.sleep(for: .milliseconds(125))
            withAnimation(.easeInOut(duration: 0.250)) { shakeOffset = 5 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.250)) { shakeOffset = 0 }
        }
    }
}

private struct RollingTemperatureFrame: View, Animatable {
    let from: Int
    let to: Int
    var progress: CGFloat
    let unit: TemperatureUnit

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let raw = Double(from) + Double(to - from) * Double(progress)
        let direction = to >= from ? 1 : -1
        let base = direction > 0 ? Int(floor(raw)) : Int(ceil(raw))
        let fraction = abs(raw - Double(base))
        ZStack(alignment: .topLeading) {
            glyphs(base)
                .offset(y: -CGFloat(direction) * CGFloat(fraction) * 75)
            if base != to || fraction > 0.001 {
                glyphs(base + direction)
                    .offset(y: CGFloat(direction) * CGFloat(1 - fraction) * 75)
            }
        }
        .blur(radius: sin(.pi * progress) * 0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func glyphs(_ number: Int) -> some View {
        HStack(alignment: .top, spacing: 1) {
            if number < 0 { SmartisanImage(name: "num_minus").frame(width: 18, height: 69) }
            ForEach(Array(String(abs(number))).indices, id: \.self) { index in
                let character = Array(String(abs(number)))[index]
                SmartisanImage(name: "num_\(character)").frame(width: 33, height: 69)
            }
            SmartisanImage(name: unit == .celsius ? "anim_c" : "anim_f")
                .frame(width: 33, height: 69)
                .padding(.leading, -2)
        }
        .frame(height: 75, alignment: .top)
    }
}

struct ElasticScrollContainer<Content: View>: View {
    let content: Content
    @State private var offset: CGFloat = 0

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) { content.offset(y: offset) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        guard value.translation.height > 0 else { return }
                        let dragged = value.translation.height * 0.5
                        let maxDrag: CGFloat = 250
                        offset = min(maxDrag * (1 - pow(100, -dragged / 100)), dragged)
                    }
                    .onEnded { _ in withAnimation(SmartisanMotion.elasticRebound) { offset = 0 } }
            )
    }
}
