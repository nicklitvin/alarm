import SwiftUI
import UIKit

/// The system date picker with 5-minute steps (SwiftUI's `DatePicker` can't do that).
struct IntervalDatePicker: UIViewRepresentable {
    @Binding var selection: Date
    var mode: UIDatePicker.Mode = .time
    var style: UIDatePickerStyle = .wheels
    var minuteInterval: Int = 5
    var minimumDate: Date? = nil
    /// Counted each time a new date or time is picked (never which one).
    var event: AnalyticsEvent? = nil

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = mode
        picker.preferredDatePickerStyle = style
        picker.minuteInterval = minuteInterval
        picker.minimumDate = minimumDate
        picker.date = selection
        picker.backgroundColor = .clear // the wheels sit on the form's own background
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        picker.contentHorizontalAlignment = .trailing // shorter dates stay at the row's edge
        picker.setContentHuggingPriority(.required, for: .horizontal)
        picker.setContentCompressionResistancePriority(.required, for: .vertical)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.parent = self
        picker.minimumDate = minimumDate
        if abs(picker.date.timeIntervalSince(selection)) >= 1 {
            picker.setDate(selection, animated: true)
        }
    }

    /// Compact pickers get the width of their longest date or time. Without this SwiftUI can squeeze them to
    /// nothing (blank and untappable); and at the width of the date they opened with, picking a longer one
    /// makes the system switch from "Jan 1, 2027" to "1/28/27" to fit.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize? {
        guard style == .compact else { return nil }
        let size = uiView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let widest = Self.widest(mode, for: uiView.traitCollection.preferredContentSizeCategory)
        return CGSize(width: max(size.width, widest, 60), height: max(size.height, 34))
    }

    private static var widths: [String: CGFloat] = [:]

    private static func widest(_ mode: UIDatePicker.Mode, for textSize: UIContentSizeCategory) -> CGFloat {
        let key = "\(mode.rawValue) \(textSize.rawValue) \(Locale.current.identifier)"
        if let known = widths[key] { return known }
        // The 28th of each month, or 10:00 in the morning and evening.
        let samples = mode == .time
            ? [DateComponents(year: 2028, month: 1, day: 1, hour: 10), DateComponents(year: 2028, month: 1, day: 1, hour: 22)]
            : (1...12).map { DateComponents(year: 2028, month: $0, day: 28) }
        // A new picker for each: one that was already laid out keeps the format it has.
        let width = samples.compactMap(Calendar.current.date(from:)).map { date in
            let picker = UIDatePicker()
            picker.datePickerMode = mode
            picker.preferredDatePickerStyle = .compact
            picker.date = date
            return picker.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
        }.max() ?? 0
        widths[key] = width
        return width
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: IntervalDatePicker
        init(parent: IntervalDatePicker) { self.parent = parent }

        @objc func changed(_ sender: UIDatePicker) {
            if let event = parent.event { Analytics.tap(event) }
            parent.selection = sender.date
        }
    }
}

extension Date {
    /// Rounds to the nearest `step` minutes (seconds dropped), e.g. 7:03 → 7:05.
    func roundedToMinutes(_ step: Int = 5, calendar: Calendar = .current) -> Date {
        let minute = calendar.component(.minute, from: self)
        let rounded = Int((Double(minute) / Double(step)).rounded()) * step
        let base = calendar.date(bySettingHour: calendar.component(.hour, from: self), minute: 0, second: 0, of: self) ?? self
        return calendar.date(byAdding: .minute, value: rounded, to: base) ?? self
    }
}
