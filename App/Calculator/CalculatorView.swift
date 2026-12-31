import SwiftUI
import UIKit

/// The Calculator tab: the expression and number on top, a keypad in the app's cards and orange
/// below. Hardware keyboards work too (digits, + − * /, Return, Delete, Esc).
struct CalculatorView: View {
    @State private var calculator = ScreenshotDemo.calculator
    @State private var copied = false
    @State private var presses = 0
    @FocusState private var focused: Bool

    /// The keypad, row by row.
    private let rows: [[CalculatorKey]] = [
        [.clear, .sign, .percent, .op(.divide)],
        [.digit(7), .digit(8), .digit(9), .op(.multiply)],
        [.digit(4), .digit(5), .digit(6), .op(.subtract)],
        [.digit(1), .digit(2), .digit(3), .op(.add)],
        [.backspace, .digit(0), .decimal, .equals],
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                display
                keypad
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            // iPad and the Mac: a calculator-sized column, not keys the width of the window.
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Calculator")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "Calculator", tab: .calculator, actions: [
                    TabHeaderAction(systemImage: copied ? "checkmark" : "doc.on.doc", label: "Copy Result",
                                    isDisabled: calculator.isError, action: copy),
                ])
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
            .onKeyPress(phases: .down) { press in
                let key: CalculatorKey? = switch press.key {
                case .return: .equals
                case .delete: .backspace
                case .escape: .clear
                default: CalculatorKey(keyboard: press.characters)
                }
                guard let key else { return .ignored }
                calculator.press(key)
                return .handled
            }
            .sensoryFeedback(.impact(weight: .light), trigger: presses)
        }
    }

    // MARK: Display

    private var display: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(calculator.expression.isEmpty ? " " : calculator.expression)
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .truncationMode(.head)
            Text(calculator.display)
                .font(.system(size: 76, weight: .light, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(calculator.isError ? Color.red : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: calculator.display)
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc", action: copy)
                        .disabled(calculator.isError)
                }
                .accessibilityLabel(calculator.isError ? "Error" : calculator.display)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    // MARK: Keypad

    private var keypad: some View {
        VStack(spacing: 12) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(rows[row], id: \.self) { key in
                        keyButton(key)
                    }
                }
            }
        }
    }

    private func keyButton(_ key: CalculatorKey) -> some View {
        let style = style(for: key)
        return Button {
            Analytics.tap(key.analyticsEvent)
            calculator.press(key)
            presses += 1
        } label: {
            Group {
                if let image = image(for: key) {
                    Image(systemName: image).font(.system(size: 26, weight: .medium))
                } else {
                    Text(title(for: key)).font(.system(size: 32, weight: .medium, design: .rounded))
                }
            }
            .foregroundStyle(style.foreground)
            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 84)
            .background(style.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(KeyPressStyle())
        .accessibilityLabel(accessibilityLabel(for: key))
    }

    private func title(for key: CalculatorKey) -> String {
        switch key {
        case .digit(let digit): String(digit)
        case .decimal: "."
        case .clear: calculator.clearTitle
        default: ""
        }
    }

    private func image(for key: CalculatorKey) -> String? {
        switch key {
        case .op(.add): "plus"
        case .op(.subtract): "minus"
        case .op(.multiply): "multiply"
        case .op(.divide): "divide"
        case .equals: "equal"
        case .sign: "plus.forwardslash.minus"
        case .percent: "percent"
        case .backspace: "delete.left"
        default: nil
        }
    }

    /// Digits on cards; C, ±, % and ⌫ in orange on gray; operators and = in solid orange
    /// (the operator just pressed turns light until the next number).
    private func style(for key: CalculatorKey) -> (foreground: Color, background: Color) {
        switch key {
        case .digit, .decimal:
            (.primary, Color(.secondarySystemGroupedBackground))
        case .op(let op) where calculator.activeOperator == op:
            (.orange, Color.orange.opacity(0.2))
        case .op, .equals:
            (.white, .orange)
        case .clear, .sign, .percent, .backspace:
            (.orange, Color(.tertiarySystemFill))
        }
    }

    private func accessibilityLabel(for key: CalculatorKey) -> String {
        switch key {
        case .digit(let digit): String(digit)
        case .decimal: "Decimal point"
        case .op(.add): "Plus"
        case .op(.subtract): "Minus"
        case .op(.multiply): "Times"
        case .op(.divide): "Divide"
        case .equals: "Equals"
        case .clear: calculator.clearTitle == "C" ? "Clear" : "All Clear"
        case .sign: "Plus Minus"
        case .percent: "Percent"
        case .backspace: "Delete"
        }
    }

    private func copy() {
        guard !calculator.isError else { return }
        Analytics.tap(.calculatorCopy)
        UIPasteboard.general.string = calculator.copyText
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copied = false
        }
    }
}

/// Keys dim a little while pressed.
private struct KeyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
