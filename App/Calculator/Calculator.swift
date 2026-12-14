import Foundation

/// The four operators, as the keys show them.
enum CalculatorOperator: String, CaseIterable, Sendable {
    case add = "+", subtract = "−", multiply = "×", divide = "÷"

    /// × and ÷ go before + and −.
    var isMultiplicative: Bool { self == .multiply || self == .divide }
}

/// One key on the calculator (or the keyboard).
enum CalculatorKey: Hashable, Sendable {
    case digit(Int)
    case decimal
    case op(CalculatorOperator)
    case equals
    /// C clears the number being typed; AC (pressed again) clears everything.
    case clear
    case sign
    case percent
    case backspace

    /// A key typed on a hardware keyboard (iPad, Mac), or nil if it isn't a calculator key.
    init?(keyboard characters: String) {
        switch characters {
        case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9": self = .digit(Int(characters)!)
        case ".", ",": self = .decimal
        case "+": self = .op(.add)
        case "-", "−": self = .op(.subtract)
        case "*", "x", "X", "×": self = .op(.multiply)
        case "/", "÷": self = .op(.divide)
        case "=", "\r", "\n": self = .equals
        case "%": self = .percent
        case "\u{7F}", "\u{8}": self = .backspace
        case "\u{1B}", "c", "C": self = .clear
        default: return nil
        }
    }
}

/// A pocket calculator: × and ÷ before + and −, the expression shown above the number, and = again
/// repeats the last step. Pure logic (no UI), so it's tested on its own.
struct Calculator: Sendable {
    /// The numbers and operators entered before the current number.
    private(set) var pending: [(number: Decimal, op: CalculatorOperator)] = []
    /// The number being typed or the last result, as typed (no grouping).
    private(set) var entry = "0"
    /// The line above the number: "12 + 7 ×" while typing, "12 + 7 =" after a result.
    private(set) var expression = ""
    /// Divided by zero (or overflowed): the display says Error until the next key.
    private(set) var isError = false
    /// The operator just pressed, highlighted on the keypad until a number is typed.
    private(set) var activeOperator: CalculatorOperator?

    /// The number on screen is being typed (digits go on the end), not a result.
    private var typing = false
    /// = was just pressed: a digit starts a new calculation.
    private var showingResult = false
    /// The last operator and number, for pressing = again (2 + 3 = = gives 8).
    private var repeatStep: (op: CalculatorOperator, number: Decimal)?

    /// Most digits a typed number can have.
    static let maxDigits = 15

    /// The big number, with thousands separators (or "Error").
    var display: String { isError ? "Error" : Self.grouped(entry) }

    /// "AC" when pressing it clears everything, "C" when it only clears the number being typed.
    var clearTitle: String { typing && entry != "0" && entry != "-0" ? "C" : "AC" }

    /// The value on screen, for Copy: as typed, without separators.
    var copyText: String { isError ? "" : (entry.hasSuffix(".") ? String(entry.dropLast()) : entry) }

    mutating func press(_ key: CalculatorKey) {
        if isError {
            // Only keys that start something new work after an error.
            switch key {
            case .digit, .decimal, .clear: self = Calculator()
            default: return
            }
            if key == .clear { return }
        }
        switch key {
        case .digit(let digit): typeDigit(digit)
        case .decimal: typeDecimal()
        case .op(let op): pressOperator(op)
        case .equals: pressEquals()
        case .clear: pressClear()
        case .sign: toggleSign()
        case .percent: pressPercent()
        case .backspace: pressBackspace()
        }
    }

    // MARK: Keys

    private mutating func startNumber(_ text: String) {
        if showingResult { pending = []; expression = ""; showingResult = false }
        entry = text
        typing = true
        activeOperator = nil
    }

    private mutating func typeDigit(_ digit: Int) {
        guard (0...9).contains(digit) else { return }
        guard typing else { startNumber(String(digit)); return }
        if entry == "0" { entry = String(digit); return }
        if entry == "-0" { entry = "-" + String(digit); return }
        guard entry.filter(\.isNumber).count < Self.maxDigits else { return }
        entry += String(digit)
    }

    private mutating func typeDecimal() {
        guard typing else { startNumber("0."); return }
        if !entry.contains(".") { entry += "." }
    }

    private mutating func pressOperator(_ op: CalculatorOperator) {
        if activeOperator != nil, !pending.isEmpty {
            // Changed their mind: 5 + × uses ×.
            pending[pending.count - 1].op = op
        } else {
            pending.append((value(of: entry), op))
        }
        activeOperator = op
        typing = false
        showingResult = false
        expression = Self.describe(pending)
    }

    private mutating func pressEquals() {
        let number = value(of: entry)
        var terms: [(number: Decimal, op: CalculatorOperator)]
        var last: Decimal
        if pending.isEmpty {
            // = again repeats the last step.
            guard let step = repeatStep else { return }
            terms = [(number, step.op)]
            last = step.number
        } else {
            terms = pending
            last = number
            repeatStep = (pending[pending.count - 1].op, number)
        }
        let written = Self.describe(terms) + " " + Self.format(last) + " ="
        guard let result = Self.evaluate(terms, last: last) else {
            fail()
            return
        }
        pending = []
        entry = Self.format(result)
        expression = written
        typing = false
        showingResult = true
        activeOperator = nil
    }

    private mutating func pressClear() {
        if clearTitle == "C" {
            entry = "0"
            typing = false
        } else {
            self = Calculator()
        }
    }

    private mutating func toggleSign() {
        if activeOperator != nil || (!typing && !showingResult && entry == "0") {
            // 5 + ± (or ± first) starts typing a negative number.
            startNumber("-0")
            return
        }
        entry = entry.hasPrefix("-") ? String(entry.dropFirst()) : "-" + entry
    }

    /// 50 + 10 % is 50 + 5 (10% of 50); otherwise % divides by 100.
    private mutating func pressPercent() {
        let number = value(of: entry)
        var result = number / 100
        if let previous = pending.last, !previous.op.isMultiplicative {
            result = previous.number * number / 100
        }
        entry = Self.format(result)
        typing = false
        activeOperator = nil
    }

    private mutating func pressBackspace() {
        guard typing else { return }
        entry.removeLast()
        if entry.isEmpty || entry == "-" { entry = entry == "-" ? "-0" : "0" }
    }

    private mutating func fail() {
        self = Calculator()
        isError = true
    }

    private func value(of text: String) -> Decimal {
        let trimmed = text.hasSuffix(".") ? String(text.dropLast()) : text
        return Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }

    // MARK: Math

    /// Works out a b c … with × and ÷ first; nil when dividing by zero or the result is too big.
    static func evaluate(_ terms: [(number: Decimal, op: CalculatorOperator)], last: Decimal) -> Decimal? {
        let numbers = terms.map(\.number) + [last]
        let ops = terms.map(\.op)
        // × and ÷ first: fold them into the running product.
        var sums: [Decimal] = [numbers[0]]
        var signs: [CalculatorOperator] = []
        for (index, op) in ops.enumerated() {
            let next = numbers[index + 1]
            switch op {
            case .multiply: sums[sums.count - 1] *= next
            case .divide:
                guard next != 0 else { return nil }
                sums[sums.count - 1] /= next
            case .add, .subtract:
                signs.append(op)
                sums.append(next)
            }
        }
        var total = sums[0]
        for (index, sign) in signs.enumerated() {
            total = sign == .add ? total + sums[index + 1] : total - sums[index + 1]
        }
        guard !total.isNaN, abs(total) < Decimal(sign: .plus, exponent: 100, significand: 1) else { return nil }
        return total
    }

    // MARK: Text

    /// A result as text: at most 12 significant digits, and scientific (1.5e20) for huge or tiny
    /// numbers. No thousands separators (see grouped).
    static func format(_ value: Decimal) -> String {
        if value.isNaN { return "Error" }
        if value == 0 { return "0" }
        let magnitude = abs(value)
        if magnitude >= Decimal(sign: .plus, exponent: 15, significand: 1)
            || magnitude < Decimal(sign: .plus, exponent: -9, significand: 1) {
            return scientific(NSDecimalNumber(decimal: value).doubleValue)
        }
        // Digits before the point, so the total stays at 12.
        var whole = magnitude
        var integerDigits = 0
        while whole >= 1 { whole /= 10; integerDigits += 1 }
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, max(0, min(10, 12 - integerDigits)), .plain)
        let text = "\(rounded)"
        return text == "-0" ? "0" : text
    }

    /// 1.5e20, -2.25e-12: up to 6 significant digits.
    private static func scientific(_ value: Double) -> String {
        let parts = String(format: "%.5e", value).split(separator: "e")
        guard parts.count == 2, let exponent = Int(parts[1]) else { return String(value) }
        var mantissa = String(parts[0])
        while mantissa.hasSuffix("0") { mantissa.removeLast() }
        if mantissa.hasSuffix(".") { mantissa.removeLast() }
        return "\(mantissa)e\(exponent)"
    }

    /// Thousands separators on the whole part: 1234567.5 → 1,234,567.5.
    static func grouped(_ text: String) -> String {
        guard !text.contains("e") else { return text }
        let negative = text.hasPrefix("-")
        let unsigned = negative ? String(text.dropFirst()) : text
        let parts = unsigned.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var whole = String(parts[0])
        var groups: [String] = []
        while whole.count > 3 {
            groups.insert(String(whole.suffix(3)), at: 0)
            whole.removeLast(3)
        }
        groups.insert(whole, at: 0)
        var result = (negative ? "-" : "") + groups.joined(separator: ",")
        if parts.count == 2 { result += "." + parts[1] }
        return result
    }

    /// "12 + 7 ×": the numbers and operators so far.
    static func describe(_ terms: [(number: Decimal, op: CalculatorOperator)]) -> String {
        terms.map { "\(grouped(format($0.number))) \($0.op.rawValue)" }.joined(separator: " ")
    }
}
