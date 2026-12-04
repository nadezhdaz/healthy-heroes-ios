import SwiftUI

struct SettingsView: View {
    @ObservedObject var reminder: FoodLogReminder
    @AppStorage(GameMotion.preferenceKey) private var reduceMotion = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var draftTime: Int?

    private static let timePickerCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    var body: some View {
        LandscapeGameScreen(title: "Settings") { _ in
            Form {
                reminderSection

                Section {
                    Toggle("Reduce Motion", isOn: $reduceMotion)
                        .frame(minHeight: 44)
                } header: {
                    Label("Accessibility", systemImage: "figure.arms.open")
                } footer: {
                    Text("Use less movement on the map, in rewards, and around the game.")
                }

                Section {
                    Text("Add something to your Food Log to earn XP. Complete quests to unlock rewards for your hero.")
                } header: {
                    Label("How to Play", systemImage: "book.closed")
                }

                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    Section {
                        LabeledContent("Version", value: version)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .tint(GameDesign.green)
            .frame(maxWidth: 620)
        }
        .task(id: scenePhase) {
            if scenePhase == .active { await reminder.refresh() }
        }
        .onChange(of: reminder.minutesAfterMidnight) { _ in draftTime = nil }
        .onChange(of: reminder.isEnabled) { enabled in
            if !enabled { draftTime = nil }
        }
    }

    private var reminderSection: some View {
        Section {
            Toggle("Daily Food Log Reminder", isOn: Binding(
                get: { reminder.isEnabled },
                set: { enabled in Task { await reminder.setEnabled(enabled) } }
            ))
            .frame(minHeight: 44)
            .disabled(!reminder.hasLoaded || reminder.isUpdating || reminder.isBlocked)

            if reminder.isEnabled {
                DatePicker("Reminder Time", selection: timeSelection, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.compact)
                    .environment(\.calendar, Self.timePickerCalendar)
                    .environment(\.timeZone, .gmt)
                    .frame(minHeight: 44)
                    .disabled(reminder.isUpdating)

                if let draftTime, draftTime != reminder.minutesAfterMidnight {
                    Button("Save Reminder Time") {
                        Task {
                            await reminder.setTime(minutesAfterMidnight: draftTime)
                            self.draftTime = nil
                        }
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .disabled(reminder.isUpdating)
                }
            }

            if reminder.isBlocked {
                Button("Open Notification Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        openURL(url)
                    }
                }
                .frame(minHeight: 44, alignment: .leading)
            }

            if reminder.hasError {
                Text("Could not save your reminder. Please try again.")
                    .foregroundStyle(.red)
            }
        } header: {
            Label("Reminders", systemImage: "bell")
        } footer: {
            if reminder.isBlocked {
                Text("Allow notifications in iOS Settings, then turn on your daily reminder here.")
            } else {
                Text("A daily reminder to add something to your Food Log.")
            }
        }
    }

    private var timeSelection: Binding<Date> {
        Binding {
            Date(timeIntervalSince1970: Double(draftTime ?? reminder.minutesAfterMidnight) * 60)
        } set: { date in
            let components = Self.timePickerCalendar.dateComponents([.hour, .minute], from: date)
            if let hour = components.hour, let minute = components.minute {
                draftTime = hour * 60 + minute
            }
        }
    }
}
