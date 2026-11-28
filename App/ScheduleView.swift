import PomodoroCore
import SwiftUI

/// 今日の予定（MTG の時間帯・終業時刻・今日だけの目標）を編集する画面
struct ScheduleView: View {
    @ObservedObject var model: AppModel

    @State private var start = Self.nextHalfHour()
    @State private var end = Self.nextHalfHour().addingTimeInterval(3600)
    @State private var title = ""
    @State private var meetingError: String?

    @State private var workdayTime = Self.today(hour: 18)
    @State private var workdayError: String?

    @State private var targetEnabled = false
    @State private var targetValue = 8

    var body: some View {
        Form {
            Section(L("MTG の予定", "Meetings")) {
                if model.state.meetings.isEmpty {
                    Text(L("まだありません", "None yet")).foregroundStyle(.secondary)
                }
                ForEach(model.state.meetings) { block in
                    HStack {
                        Text(meetingLine(block)).monospacedDigit()
                        if model.state.startedMeetingIDs.contains(block.id), block.end > model.now {
                            Text(L("進行中", "Now")).font(.caption).foregroundStyle(.blue)
                        }
                        Spacer()
                        Button(role: .destructive) { model.removeMeeting(id: block.id) } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help(L("削除", "Remove"))
                    }
                }
                HStack {
                    DatePicker("", selection: $start, displayedComponents: .hourAndMinute).labelsHidden()
                    Text("–")
                    DatePicker("", selection: $end, displayedComponents: .hourAndMinute).labelsHidden()
                    TextField(L("タイトル（任意）", "Title (optional)"), text: $title)
                    Button(L("追加", "Add"), action: addMeeting)
                }
                if let meetingError {
                    Text(meetingError).font(.callout).foregroundStyle(.red)
                }
            }

            Section(L("今日は何時まで", "Workday End")) {
                HStack {
                    if let current = model.state.workdayEnd {
                        Text(L("終業 \(formatTimeOfDay(current))", "Ends at \(formatTimeOfDay(current))"))
                    } else {
                        Text(L("決めていません", "Not set")).foregroundStyle(.secondary)
                    }
                    Spacer()
                    // 入力途中の時刻で今日が終わらないよう、ボタンを押したときだけ反映する
                    DatePicker("", selection: $workdayTime, displayedComponents: .hourAndMinute).labelsHidden()
                    Button(L("設定", "Set"), action: setWorkdayEnd)
                    if model.state.workdayEnd != nil {
                        Button(L("解除", "Clear")) { model.setWorkdayEnd(nil) }
                    }
                }
                if let workdayError {
                    Text(workdayError).font(.callout).foregroundStyle(.red)
                }
            }

            Section(L("今日の目標", "Today's Goal")) {
                Toggle(L("今日だけ目標回数を変える（設定は \(model.settings.dailyTarget) 回）",
                         "Change the goal for today only (default \(model.settings.dailyTarget))"),
                       isOn: $targetEnabled)
                if targetEnabled {
                    Stepper(value: $targetValue, in: 1...30) {
                        Text(L("今日の目標 \(targetValue) 回", "Today's goal: \(targetValue) sessions")).monospacedDigit()
                    }
                }
            }

            if let outlook = model.outlook() {
                Section(L("見通し", "Outlook")) {
                    Text(outlookSummary(outlook, target: model.engine.dailyTarget)).monospacedDigit()
                    if let capacity = outlook.capacity, let end = outlook.workdayEnd {
                        Text(L("\(formatTimeOfDay(end)) までにあと \(capacity) 回できます",
                               "\(capacity) more sessions fit before \(formatTimeOfDay(end))"))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            if let override = model.state.targetOverride {
                targetEnabled = true
                targetValue = override
            } else {
                targetValue = model.settings.dailyTarget
            }
            if let current = model.state.workdayEnd { workdayTime = current }
        }
        .onChange(of: targetEnabled) { _, enabled in model.setTargetOverride(enabled ? targetValue : nil) }
        .onChange(of: targetValue) { _, value in if targetEnabled { model.setTargetOverride(value) } }
    }

    private func addMeeting() {
        do {
            try model.addMeeting(start: start, end: end, title: title)
            meetingError = nil
            title = ""
            start = end
            end = end.addingTimeInterval(3600)
        } catch ScheduleError.endNotAfterStart {
            meetingError = L("終了は開始より後の時刻にしてください", "End must be after start")
        } catch {
            meetingError = L("もう終わっている時間帯です", "That time has already passed")
        }
    }

    private func setWorkdayEnd() {
        guard workdayTime > Date() else {
            workdayError = L("もう過ぎた時刻です", "That time has already passed")
            return
        }
        workdayError = nil
        model.setWorkdayEnd(workdayTime)
    }

    private static func today(hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
    }

    /// 次のちょうど・半の時刻（MTG の開始の初期値）
    private static func nextHalfHour() -> Date {
        let now = Date()
        let minute = Calendar.current.component(.minute, from: now)
        let add = minute < 30 ? 30 - minute : 60 - minute
        let rounded = Calendar.current.date(byAdding: .minute, value: add, to: now) ?? now
        return Calendar.current.date(bySetting: .second, value: 0, of: rounded) ?? rounded
    }
}
