// Types and logic mirrored from the Swift app (Shared/AlarmItem.swift, TimeFormat.swift, UpNext.swift,
// App/Todos/DueSuggestions.swift). Keep them in sync when the app's behaviour changes.

export type Weekday = 1 | 2 | 3 | 4 | 5 | 6 | 7 // 1 = Sunday, like Calendar

export interface Alarm {
  id: string
  hour: number
  minute: number
  label: string
  weekdays: Weekday[]
  isEnabled: boolean
  skippedOccurrence?: number // epoch ms of a dismissed ring
  sound?: AlarmSound
  /** One-time alarms: removed once they've rung (or the ring was dismissed). */
  deletesAfterRinging?: boolean
}

/** Shared/AlarmSound.swift: Default is the system sound, the rest are bundled tones. */
export type AlarmSound = 'default' | 'chime' | 'beacon' | 'pulse' | 'rise' | 'bells'
export const ALARM_SOUNDS: { id: AlarmSound; name: string }[] = [
  { id: 'default', name: 'Default' }, { id: 'chime', name: 'Chime' }, { id: 'beacon', name: 'Beacon' },
  { id: 'pulse', name: 'Pulse' }, { id: 'rise', name: 'Rise' }, { id: 'bells', name: 'Bells' },
]
export const soundName = (s?: AlarmSound) => ALARM_SOUNDS.find((x) => x.id === (s ?? 'default'))!.name

export interface TimerItem {
  id: string
  label: string
  duration: number // seconds
  state: 'running' | 'paused' | 'ringing'
  fireDate: number // epoch ms
  remaining: number // seconds, while paused
}

/** The stopwatch (Shared/Stopwatch.swift): times, not a counter, so it keeps counting. */
export interface Stopwatch { startedAt?: number; accumulated: number; laps: number[] }
export const emptyStopwatch: Stopwatch = { accumulated: 0, laps: [] }
export const stopwatchElapsed = (s: Stopwatch, now: number) => s.accumulated + (s.startedAt !== undefined ? Math.max(0, now - s.startedAt) / 1000 : 0)
export const stopwatchIsReset = (s: Stopwatch) => s.startedAt === undefined && s.accumulated === 0 && s.laps.length === 0
/** "1:05.07" or "1:02:03.50". */
export function formatStopwatch(seconds: number) {
  const cs = Math.floor(Math.max(0, seconds) * 100 + 0.0001)
  const h = Math.floor(cs / 360000), m = Math.floor(cs / 6000) % 60, s = Math.floor(cs / 100) % 60, c = cs % 100
  const two = (n: number) => String(n).padStart(2, '0')
  return h > 0 ? `${h}:${two(m)}:${two(s)}.${two(c)}` : `${m}:${two(s)}.${two(c)}`
}

/** A timer used before (the Recents list). */
export interface RecentTimer {
  duration: number // seconds
  label: string
}

export const recentID = (r: RecentTimer) => `${r.duration}|${r.label}`

/** The latest three different durations, filled with 5, 10 and 15 min (RecentTimer.latestTimes). */
export function latestTimes(recents: RecentTimer[], count = 3): RecentTimer[] {
  const out: RecentTimer[] = []
  for (const r of recents) { if (!out.some((x) => x.duration === r.duration)) out.push(r); if (out.length === count) return out }
  for (const m of [5, 10, 15]) if (out.length < count && !out.some((x) => x.duration === m * 60)) out.push({ duration: m * 60, label: '' })
  return out
}

/** What New Timer offers: the quick times, or the last three times (RecentTimer.newTimerChoices). */
export function newTimerChoices(recents: RecentTimer[], quickTimes: number[] | undefined, useRecent: boolean): RecentTimer[] {
  if (useRecent) return latestTimes(recents)
  const times = [...(quickTimes ?? []).filter((s) => s > 0).slice(0, 3)]
  for (const d of [300, 600, 900]) if (times.length < 3) times.push(d)
  return times.map((duration) => ({ duration, label: '' }))
}

/** Newest first, no duplicates, at most 12. */
export function addRecent(recents: RecentTimer[], timer: RecentTimer) {
  return [timer, ...recents.filter((r) => recentID(r) !== recentID(timer))].slice(0, 12)
}

export interface Todo {
  id: string
  title: string
  details: string
  due?: number
  isDone: boolean
  completedAt?: number
  createdAt: number
  /** Its place on the To-Do tab, set by dragging (TodoItem.sortIndex). */
  sortIndex?: number
}

export interface Note {
  id: string
  title: string
  body: string
  createdAt: number
  updatedAt: number
  isPinned: boolean
  sortIndex: number
  /** Set when deleted: the note waits in Recently Deleted for 30 days (NotesTrash). */
  deletedAt?: number
}

/** Deleting a note moves it to Recently Deleted (a blank note is just removed). */
export function trashNote(notes: Note[], id: string, now = Date.now()): Note[] {
  return notes.flatMap((n) => (n.id !== id ? [n] : !n.title.trim() && !n.body.trim() ? [] : [{ ...n, deletedAt: now }]))
}
/** Whole days left before a deleted note is removed. */
export const trashDaysLeft = (n: Note, now: number) => Math.max(0, Math.ceil((30 * 864e5 - (now - (n.deletedAt ?? now))) / 864e5))

export type NotesSort = 'edited' | 'created' | 'title'

export interface Settings {
  alarmHeadsUpEnabled: boolean
  alarmHeadsUpMinutes: number
  /** Hours before a ring that the alarm shows in the widgets, with Dismiss (Alarm settings). */
  alarmWidgetHours: number
  todoDueAlertEnabled: boolean
  todoEarlyReminderMinutes: number
  weeklyNudgeEnabled: boolean
  notesSort: NotesSort
  todoQuickTimes: number[] // minutes after midnight
  timerQuickTimes: number[] // seconds
  timerUsesRecentTimes: boolean
  widgetShowsAlarms: boolean
  widgetShowsTimedTodos: boolean
  widgetShowsUntimedTodos: boolean
  /** Mac: the floating quick launcher (an X that opens a tab). */
  macLauncher?: boolean
  /** Light or Dark for the whole app, or follow the system (every tab's settings). */
  appearance?: Appearance
}

export type Appearance = 'system' | 'light' | 'dark'

export const defaultSettings: Settings = {
  alarmHeadsUpEnabled: true,
  alarmHeadsUpMinutes: 60,
  alarmWidgetHours: 12,
  todoDueAlertEnabled: true,
  todoEarlyReminderMinutes: 0,
  weeklyNudgeEnabled: true,
  notesSort: 'edited',
  todoQuickTimes: [8 * 60, 14 * 60, 21 * 60],
  timerQuickTimes: [300, 600, 900],
  timerUsesRecentTimes: false,
  widgetShowsAlarms: true,
  widgetShowsTimedTodos: true,
  widgetShowsUntimedTodos: true,
}

export const uid = () => Math.random().toString(36).slice(2, 10)

const DAY = 24 * 3600 * 1000
export const WORKDAYS: Weekday[] = [2, 3, 4, 5, 6]
export const WEEKEND: Weekday[] = [1, 7]
export const ALL_DAYS: Weekday[] = [1, 2, 3, 4, 5, 6, 7]
const SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const INITIAL = ['S', 'M', 'T', 'W', 'T', 'F', 'S']
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

export const weekdayInitial = (d: Weekday) => INITIAL[d - 1]
export const weekdayShort = (d: Weekday) => SHORT[d - 1]
export const weekdayLong = (d: Weekday) => LONG[d - 1]
export const weekdayOf = (ms: number) => (new Date(ms).getDay() + 1) as Weekday

const sameSet = (a: Weekday[], b: Weekday[]) => a.length === b.length && b.every((d) => a.includes(d))

// MARK: - Time formatting (12-hour, like a US iPhone)

export function timeParts(hour: number, minute: number): { time: string; period: string } {
  const h = hour % 12 === 0 ? 12 : hour % 12
  return { time: `${h}:${String(minute).padStart(2, '0')}`, period: hour < 12 ? 'AM' : 'PM' }
}

export function timeString(hour: number, minute: number) {
  const p = timeParts(hour, minute)
  return `${p.time} ${p.period}`
}

export function timeOf(ms: number) {
  const d = new Date(ms)
  return timeString(d.getHours(), d.getMinutes())
}

export function clock(seconds: number) {
  const total = Math.max(0, Math.ceil(seconds))
  const h = Math.floor(total / 3600), m = Math.floor((total % 3600) / 60), s = total % 60
  return h > 0 ? `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}` : `${m}:${String(s).padStart(2, '0')}`
}

export function durationName(seconds: number) {
  const total = Math.max(0, Math.round(seconds))
  const h = Math.floor(total / 3600), m = Math.floor((total % 3600) / 60), s = total % 60
  const unit = (n: number, name: string) => (n > 0 ? `${n} ${name}${n === 1 ? '' : 's'}` : null)
  const parts = [unit(h, 'hour'), unit(m, 'minute'), unit(s, 'second')].filter(Boolean)
  return parts.length ? parts.join(' ') : '0 seconds'
}

export function compactDuration(seconds: number) {
  if (seconds >= 3600 && seconds % 3600 === 0) return `${seconds / 3600} hr`
  if (seconds >= 60 && seconds % 60 === 0) return `${seconds / 60} min`
  if (seconds < 60) return `${seconds} sec`
  return clock(seconds)
}

export function countdown(from: number, to: number) {
  const total = Math.max(1, Math.ceil((to - from) / 60000))
  const d = Math.floor(total / 1440), h = Math.floor((total % 1440) / 60), m = total % 60
  if (d > 0) return h > 0 ? `${d}d ${h}h` : `${d}d`
  if (h > 0) return m > 0 ? `${h}h ${m}m` : `${h}h`
  return `${m}m`
}

export function leadTimeName(minutes: number) {
  if (minutes === 0) return 'Off'
  if (minutes === 1440) return '1 day'
  if (minutes % 60 === 0) return minutes === 60 ? '1 hour' : `${minutes / 60} hours`
  return `${minutes} min`
}

const startOfDay = (ms: number) => {
  const d = new Date(ms)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}
const dayDiff = (from: number, to: number) => Math.round((startOfDay(to) - startOfDay(from)) / DAY)

export function dayDescription(ms: number, now: number) {
  const diff = dayDiff(now, ms)
  if (diff === 0) return 'Today'
  if (diff === 1) return 'Tomorrow'
  return weekdayLong(weekdayOf(ms))
}

/** "5:00 PM", "Tomorrow 9:00 AM", "Fri 9:00 AM", "Nov 14, 9:00 AM" */
export function dueDescription(ms: number, now: number) {
  const time = timeOf(ms)
  const diff = dayDiff(now, ms)
  if (diff === 0) return time
  if (diff === 1) return `Tomorrow ${time}`
  if (diff === -1) return `Yesterday ${time}`
  if (diff >= 2 && diff <= 6) return `${weekdayShort(weekdayOf(ms))} ${time}`
  const d = new Date(ms)
  return `${MONTHS[d.getMonth()]} ${d.getDate()}, ${time}`
}

export function roundTo5(ms: number) {
  const d = new Date(ms)
  d.setSeconds(0, 0)
  d.setMinutes(Math.round(d.getMinutes() / 5) * 5)
  return d.getTime()
}

// MARK: - Alarms

export const alarmTitle = (a: Alarm) => a.label.trim() || 'Alarm'

export function repeatSummary(a: Alarm) {
  const days = a.weekdays
  if (days.length === 0) return 'Once'
  if (days.length === 7) return 'Every day'
  if (sameSet(days, WORKDAYS)) return 'Weekdays'
  if (sameSet(days, WEEKEND)) return 'Weekends'
  return [...days].sort((x, y) => ((x + 5) % 7) - ((y + 5) % 7)).map(weekdayShort).join(', ')
}

/** Next scheduled time strictly after `after`, ignoring dismissal. */
export function nextOccurrence(a: Alarm, after: number): number | undefined {
  const base = new Date(after)
  for (let i = 0; i <= 8; i++) {
    const d = new Date(base)
    d.setDate(base.getDate() + i)
    d.setHours(a.hour, a.minute, 0, 0)
    const t = d.getTime()
    if (t <= after) continue
    if (a.weekdays.length === 0 || a.weekdays.includes(weekdayOf(t))) return t
  }
  return undefined
}

/** Next time it actually rings (skips a dismissed ring). */
export function nextFire(a: Alarm, after: number): number | undefined {
  if (!a.isEnabled) return undefined
  let cursor = after
  for (let i = 0; i < 3; i++) {
    const t = nextOccurrence(a, cursor)
    if (t === undefined) return undefined
    if (a.skippedOccurrence !== undefined && Math.abs(a.skippedOccurrence - t) < 1000) {
      if (a.weekdays.length === 0) return undefined
      cursor = t
      continue
    }
    return t
  }
  return undefined
}

export function nextAlarm(alarms: Alarm[], now: number) {
  let best: { alarm: Alarm; date: number } | undefined
  for (const a of alarms) {
    const t = nextFire(a, now)
    if (t !== undefined && (!best || t < best.date)) best = { alarm: a, date: t }
  }
  return best
}

// MARK: - To-dos

export const isOverdue = (t: Todo, now: number) => !t.isDone && t.due !== undefined && t.due <= now

export function sortTodos(todos: Todo[]) {
  return [...todos].sort((a, b) => {
    if (a.isDone !== b.isDone) return a.isDone ? 1 : -1
    if (a.due !== undefined && b.due !== undefined && a.due !== b.due) return a.due - b.due
    if (a.due !== undefined && b.due === undefined) return -1
    if (a.due === undefined && b.due !== undefined) return 1
    return a.createdAt - b.createdAt
  })
}

/** The To-Do tab's order: your arranged places, then never-placed to-dos by deadline (inListOrder). */
export function todosInListOrder(todos: Todo[]) {
  const byDeadline = sortTodos(todos).map((t) => t.id)
  return [...todos].sort((a, b) => {
    if (a.sortIndex !== undefined && b.sortIndex !== undefined && a.sortIndex !== b.sortIndex) return a.sortIndex - b.sortIndex
    if (a.sortIndex !== undefined && b.sortIndex === undefined) return -1
    if (a.sortIndex === undefined && b.sortIndex !== undefined) return 1
    return byDeadline.indexOf(a.id) - byDeadline.indexOf(b.id)
  })
}

/** The To-Do tab's two open sections (tabSections): no deadline in your order, then deadlines soonest first. */
export function todoSections(todos: Todo[]) {
  const open = todos.filter((t) => !t.isDone)
  return { todos: todosInListOrder(open.filter((t) => t.due === undefined)), deadlines: sortTodos(open.filter((t) => t.due !== undefined)) }
}

/** Where a new to-do goes: just before the first with a later deadline (or none); otherwise last. */
export function sortIndexForNew(open: Todo[], due: number | undefined) {
  const list = todosInListOrder(open)
  const last = Math.max(-1, ...list.map((t) => t.sortIndex ?? -1)) + 1
  if (due === undefined) return last
  const next = list.findIndex((t) => t.due === undefined || t.due > due)
  if (next === -1) return last
  const after = list[next].sortIndex ?? next
  const before = next > 0 ? (list[next - 1].sortIndex ?? next - 1) : after - 2
  return (before + after) / 2
}

/** Drop `id` onto `target` (press and hold, then drag): renumbers the open to-dos' places. */
export function moveTodo(open: Todo[], id: string, target: string): Map<string, number> {
  const order = todosInListOrder(open).map((t) => t.id)
  const from = order.indexOf(id), to = order.indexOf(target)
  if (from === -1 || to === -1 || from === to) return new Map()
  order.splice(from, 1)
  order.splice(to, 0, id)
  return new Map(order.map((x, i) => [x, i]))
}

export interface Suggestion { title: string; date: number }

export function dueSuggestions(now: number): Suggestion[] {
  const result: Suggestion[] = []
  const d = new Date(now)
  const minutesNow = d.getHours() * 60 + d.getMinutes()
  const at = (dayOffset: number, h: number) => {
    const x = new Date(now)
    x.setDate(x.getDate() + dayOffset)
    x.setHours(h, 0, 0, 0)
    return x.getTime()
  }
  const inHour = new Date(now + 3600_000)
  inHour.setSeconds(0, 0)
  inHour.setMinutes(Math.ceil(inHour.getMinutes() / 5) * 5)
  result.push({ title: 'In 1 hour', date: inHour.getTime() })
  if (minutesNow < 12 * 60) result.push({ title: 'This afternoon', date: at(0, 15) })
  if (minutesNow < 16 * 60) result.push({ title: 'This evening', date: at(0, 18) })
  if (minutesNow < 20 * 60 + 30) result.push({ title: 'Tonight', date: at(0, 21) })
  result.push({ title: 'Tomorrow morning', date: at(1, 9) })
  if (minutesNow >= 16 * 60) result.push({ title: 'Tomorrow evening', date: at(1, 18) })
  const weekday = d.getDay() + 1
  if (weekday >= 2 && weekday <= 5) result.push({ title: 'This weekend', date: at(7 - weekday, 10) })
  else result.push({ title: 'Next week', date: at(weekday === 1 ? 1 : 9 - weekday, 9) })
  return result
}

export const DEFAULT_QUICK_TIMES = [8 * 60, 14 * 60, 21 * 60]
export const QUICK_TIME_COUNT = 3

/** Exactly three, sorted and unique; missing ones filled from the defaults (AppSettings.parseQuickTimes). */
export function cleanQuickTimes(list: number[] | undefined) {
  const unique = [...new Set((list ?? []).filter((m) => Number.isInteger(m) && m >= 0 && m < 1440))].sort((a, b) => a - b).slice(0, QUICK_TIME_COUNT)
  for (const d of DEFAULT_QUICK_TIMES) if (unique.length < QUICK_TIME_COUNT && !unique.includes(d)) unique.push(d)
  return unique.sort((a, b) => a - b)
}

/** "9 AM", "9:30 AM" (QuickTime.label). */
export function quickTimeLabel(minutes: number) {
  const { time, period } = timeParts(Math.floor(minutes / 60), minutes % 60)
  return `${minutes % 60 === 0 ? time.replace(':00', '') : time} ${period}`
}

/** The next of your quick times from now (QuickTime.nextDefault). */
export function nextQuickTime(now: number, times: number[] | undefined) {
  return Math.min(...cleanQuickTimes(times).map((m) => applyQuickTime(now, m, now)))
}

/** Keep the day, set the time; if that's already past, the next day. */
export function applyQuickTime(date: number, minutes: number, now: number) {
  const d = new Date(date)
  d.setHours(Math.floor(minutes / 60), minutes % 60, 0, 0)
  if (d.getTime() <= now) d.setDate(d.getDate() + 1)
  return d.getTime()
}

// MARK: - Notes

export const noteTitle = (n: Note) => n.title.trim() || linkDisplay(readableNote(n.body)).split('\n').find((l) => l.trim())?.trim() || 'New Note'

// Pictures in notes (NoteImageText in App/Notes/Note.swift): a line of its own, "[image:<id>]".
const IMAGE_LINE = /^\[image:([A-Za-z0-9-]+)\]$/
export const imageToken = (id: string) => `[image:${id}]`
export const imageIdInLine = (line: string) => line.match(IMAGE_LINE)?.[1] ?? null
export const noteImageIds = (body: string) => body.split('\n').map(imageIdInLine).filter((x): x is string => !!x)
/** "[Image]" instead of the picture's ID, and no copyable sections' "```" lines, for previews and copying. */
export const readableNote = (body: string) => {
  const lines = body.split('\n')
  const fences = fenceLineIndices(lines)
  return lines.flatMap((l, i) => (fences.has(i) ? [] : [imageIdInLine(l) ? '[Image]' : l])).join('\n')
}

// Copyable sections (NoteSections in App/Notes/NoteSections.swift): the lines between two "```" lines,
// drawn as a rounded box with a copy button. Ranges are [start, end) offsets into the note's text.
export const FENCE = '```'
export type NoteSection = { open: [number, number]; close: [number, number]; content: [number, number]; whole: [number, number] }
const isFence = (line: string) => line.trim() === FENCE

/** Every section, in order. Fences pair up from the top; a lone "```" is just text. */
export function noteSections(text: string): NoteSection[] {
  if (!text.includes(FENCE)) return []
  const out: NoteSection[] = []
  let open: [number, number] | null = null
  let pos = 0
  for (const line of text.split('\n')) {
    const r: [number, number] = [pos, pos + line.length]
    if (isFence(line)) {
      if (open) {
        const cs = open[1] + 1
        const start = Math.min(cs, r[0])
        out.push({ open, close: r, content: [start, start + Math.max(0, r[0] - 1 - cs)], whole: [open[0], r[1]] })
        open = null
      } else open = r
    }
    pos += line.length + 1
  }
  return out
}

/** Which lines (by index) are section fences. */
export function fenceLineIndices(lines: string[]): Set<number> {
  const out = new Set<number>()
  let open: number | null = null
  lines.forEach((line, i) => {
    if (!isFence(line)) return
    if (open === null) { open = i; return }
    out.add(open); out.add(i); open = null
  })
  return out
}

export const sectionCopyText = (text: string, s: NoteSection) => linkExpanded(readableNote(text.slice(s.content[0], s.content[1])))

/** `[start, end)` plus a line break after it (or before it, at the end of the text). */
function withLineBreak([start, end]: [number, number], text: string): [number, number] {
  if (end < text.length) return [start, end + 1]
  if (start > 0) return [start - 1, end]
  return [start, end]
}

/** Removes a section and its text, leaving no blank line. */
export function removeSection(text: string, s: NoteSection): { text: string; caret: number } {
  const [a, b] = withLineBreak(s.whole, text)
  return { text: text.slice(0, a) + text.slice(b), caret: a }
}

/** The section button: inside a section it takes the box away; with lines selected it boxes them; otherwise an empty section on this line (if empty) or below it. */
export function toggleSection(text: string, start: number, end: number): { text: string; caret: number } {
  const inside = noteSections(text).find((s) => start >= s.open[0] && start <= s.close[1])
  if (inside) {
    const content = text.slice(inside.content[0], inside.content[1])
    return { text: text.slice(0, inside.whole[0]) + content + text.slice(inside.whole[1]), caret: inside.open[0] + content.length }
  }
  const [lineStart, lineEnd] = lineBounds(text, start)
  if (end > start) {
    const last = end > start && text[end - 1] === '\n' ? end - 1 : end
    const [, blockEnd] = lineBounds(text, last)
    const body = text.slice(lineStart, blockEnd)
    return { text: text.slice(0, lineStart) + `${FENCE}\n${body}\n${FENCE}` + text.slice(blockEnd), caret: lineStart + FENCE.length + 1 + body.length }
  }
  if (lineStart === lineEnd) return { text: text.slice(0, lineStart) + `${FENCE}\n\n${FENCE}` + text.slice(lineEnd), caret: lineStart + FENCE.length + 1 }
  return { text: text.slice(0, lineEnd) + `\n${FENCE}\n\n${FENCE}` + text.slice(lineEnd), caret: lineEnd + 1 + FENCE.length + 1 }
}

/** Typing "/section" (a whole word) makes a section in its place, cursor inside. `text` already has the typing; `caret` is after it. */
export function sectionSlashCommand(text: string, caret: number): { text: string; caret: number } | null {
  const command = '/section'
  let start = caret - command.length
  if (start < 0 || text.slice(start, caret).toLowerCase() !== command) return null
  const isSpace = (c: string | undefined) => c === '\n' || c === ' ' || c === '\t'
  if ((start > 0 && !isSpace(text[start - 1])) || (caret < text.length && !isSpace(text[caret]))) return null
  if (start > 0 && text[start - 1] === ' ') start -= 1
  const without = text.slice(0, start) + text.slice(caret)
  if (noteSections(without).some((s) => start >= s.open[0] && start <= s.close[1])) return null
  return toggleSection(without, start, start)
}

export type SectionEdit = { kind: 'replace'; text: string; caret: number } | { kind: 'select'; start: number; end: number }

/** Keeps sections whole while typing (see NoteSections.edit): Backspace at a section's edge selects it, Delete then removes it. */
export function sectionEdit(text: string, start: number, end: number, replacement: string): SectionEdit | null {
  const all = noteSections(text)
  if (!all.length) return null
  const put = (at: number, insert: string): SectionEdit => ({ kind: 'replace', text: text.slice(0, at) + insert + text.slice(at), caret: at + insert.length })
  if (start === end) {
    if (!replacement) return null
    for (const s of all) {
      if (start >= s.open[0] && start <= s.open[1]) return put(s.content[0], replacement)
      if (start === s.close[0] && s.close[0] > s.open[1]) return put(s.close[0] - 1, replacement)
      if (start > s.close[0] && start <= s.close[1]) return put(s.close[1], '\n' + (replacement === '\n' ? '' : replacement))
    }
    return null
  }
  const hits = (a: number, b: number) => start < b && end > a
  const touched = all.filter((s) => {
    const openStart = s.open[0] > 0 ? s.open[0] - 1 : s.open[0]
    const closeStart = Math.max(s.open[1], s.close[0] - 1)
    return hits(openStart, s.open[1] + 1) || hits(closeStart, Math.min(text.length, s.close[1] + 1))
  })
  if (!touched.length) return null
  if (touched.every((s) => start <= s.whole[0] && end >= s.whole[1])) {
    let a = Math.min(start, ...touched.map((s) => s.whole[0])), b = Math.max(end, ...touched.map((s) => s.whole[1]))
    if (!replacement) [a, b] = withLineBreak([a, b], text)
    return { kind: 'replace', text: text.slice(0, a) + replacement + text.slice(b), caret: a + replacement.length }
  }
  if (end - start === 1 && !replacement && touched.length === 1) {
    const s = touched[0]
    if (s.content[0] === s.content[1]) { const r = removeSection(text, s); return { kind: 'replace', ...r } }
    return { kind: 'select', start: s.whole[0], end: s.whole[1] }
  }
  return { kind: 'select', start: Math.min(start, ...touched.map((s) => s.whole[0])), end: Math.max(end, ...touched.map((s) => s.whole[1])) }
}

/** Return: "```" + Return makes a section; Return on an empty last line of a section leaves it. */
export function sectionReturn(text: string, at: number): { text: string; caret: number } | null {
  const [ls, le] = lineBounds(text, at)
  const all = noteSections(text)
  if (at === le && isFence(text.slice(ls, le)) && !all.some((s) => s.open[0] === ls || s.close[0] === ls)) {
    return { text: text.slice(0, ls) + `${FENCE}\n\n${FENCE}` + text.slice(le), caret: ls + FENCE.length + 1 }
  }
  if (ls !== le) return null
  const s = all.find((x) => x.content[1] === ls && x.content[1] > x.content[0] && ls > x.content[0])
  if (!s) return null
  const without = text.slice(0, ls - 1) + text.slice(ls)
  const closeEnd = s.close[1] - 1
  return { text: without.slice(0, closeEnd) + '\n' + without.slice(closeEnd), caret: closeEnd + 1 }
}

/** The cursor never rests on a hidden fence line: forward it goes into (or past) the section, back it goes to the line before. */
export function sectionCaret(at: number, previous: number | null, text: string): { caret: number; needsLine: boolean } | null {
  for (const s of noteSections(text)) {
    const forward = (previous ?? -1) < at
    if (at >= s.open[0] && at <= s.open[1]) return forward || s.open[0] === 0 ? { caret: s.content[0], needsLine: false } : { caret: s.open[0] - 1, needsLine: false }
    if (at >= s.close[0] && at <= s.close[1]) {
      if (!forward && s.close[0] > s.open[1]) return { caret: s.close[0] - 1, needsLine: false }
      if (s.close[1] < text.length) return { caret: s.close[1] + 1, needsLine: false }
      return { caret: text.length + 1, needsLine: true }
    }
  }
  return null
}
/** Pasting a picture: on a line of its own, with the cursor on the line below. */
export function insertImage(text: string, id: string, at: number): { text: string; caret: number } {
  const before = at > 0 && text[at - 1] !== '\n' ? '\n' : ''
  const after = at < text.length && text[at] === '\n' ? '' : '\n'
  const out = text.slice(0, at) + before + imageToken(id) + after + text.slice(at)
  return { text: out, caret: Math.min(out.length, at + before.length + imageToken(id).length + 1) }
}

export function notePreview(n: Note) {
  const lines = linkDisplay(readableNote(n.body)).split('\n').map((l) => (l.startsWith('☐ ') || l.startsWith('☑ ') ? l.slice(2) : l).trim()).filter(Boolean)
  if (!n.title.trim() && lines.length) lines.shift()
  return lines.join(' ')
}

// Lists in notes (NoteChecklist in App/Notes/Note.swift): "☐ " to do, "☑ " done, "• " bullet, "1. " numbered.
export const UNCHECKED = '☐ '
export const CHECKED = '☑ '
export const BULLET = '• '
export type LineKind = 'plain' | 'unchecked' | 'checked' | 'bullet' | 'numbered'
export type ListStyle = 'checklist' | 'bullets' | 'numbers'
const NUMBER = /^(\d{1,3})\. /

export const lineKind = (line: string): LineKind =>
  line.startsWith(UNCHECKED) ? 'unchecked' : line.startsWith(CHECKED) ? 'checked' : line.startsWith(BULLET) ? 'bullet'
    : NUMBER.test(line) ? 'numbered' : 'plain'
/** The length of the line's list marker ("☐ ", "• ", "12. "), 0 for plain text. */
export const prefixLength = (line: string) => {
  const k = lineKind(line)
  return k === 'plain' ? 0 : k === 'numbered' ? line.match(NUMBER)![0].length : 2
}
const isItem = (k: LineKind) => k === 'unchecked' || k === 'checked'

/** Where Return in a note's title puts the cursor: the start of the first line's text (after its box, bullet or number). */
export function firstLineCaret(body: string): number {
  return prefixLength(body.split('\n')[0])
}

/** [start, end) of the line containing `at`, without its line break. */
export function lineBounds(text: string, at: number): [number, number] {
  const start = text.lastIndexOf('\n', Math.max(0, at - 1)) + 1
  const nl = text.indexOf('\n', at)
  return [at === 0 ? 0 : start, nl === -1 ? text.length : nl]
}

export function toggleItem(text: string, at: number): string | null {
  const [s, e] = lineBounds(text, at)
  const kind = lineKind(text.slice(s, e))
  if (!isItem(kind)) return null
  return text.slice(0, s) + (kind === 'unchecked' ? CHECKED : UNCHECKED) + text.slice(s + 2)
}

/** Numbers every run of numbered lines 1, 2, 3…, keeping the cursor on the same text. */
export function renumber(text: string, caret: number): { text: string; caret: number } {
  let count = 0, pos = 0, newCaret = caret
  const lines = text.split('\n').map((line) => {
    const m = line.match(NUMBER)
    const start = pos
    pos += line.length + 1
    if (!m) { count = 0; return line }
    const prefix = `${++count}. `
    if (m[0] === prefix) return line
    if (caret >= start + m[0].length) newCaret += prefix.length - m[0].length
    return prefix + line.slice(m[0].length)
  })
  return { text: lines.join('\n'), caret: newCaret }
}

/** The list button's options: make the selected lines that kind of list, or back into text. */
export function toggleList(style: ListStyle, text: string, selStart: number, selEnd: number): { text: string; caret: number } {
  const [s] = lineBounds(text, selStart)
  const [, e] = lineBounds(text, selEnd)
  const lines = text.slice(s, e).split('\n')
  const matches = (k: LineKind) => (style === 'checklist' ? isItem(k) : style === 'bullets' ? k === 'bullet' : k === 'numbered')
  const all = lines.every((l) => matches(lineKind(l)))
  let delta = 0, n = 0
  const changed = lines.map((l) => {
    const old = prefixLength(l)
    if (all) { delta -= old; return l.slice(old) }
    n++
    if (matches(lineKind(l))) return l
    const prefix = style === 'checklist' ? UNCHECKED : style === 'bullets' ? BULLET : `${n}. `
    delta += prefix.length - old
    return prefix + l.slice(old)
  })
  const out = text.slice(0, s) + changed.join('\n') + text.slice(e)
  return renumber(out, Math.min(out.length, Math.max(s, selEnd + delta)))
}

/** Return on a list line starts the next one (the next number for numbered lists); on an empty one it ends the list. */
export function checklistReturn(text: string, at: number): { text: string; caret: number } | null {
  const [s, e] = lineBounds(text, at)
  const line = text.slice(s, e)
  const kind = lineKind(line)
  const len = prefixLength(line)
  if (kind === 'plain' || at < s + len) return null
  if (!line.slice(len).trim()) return renumber(text.slice(0, s) + text.slice(e), s)
  const next = kind === 'bullet' ? BULLET : kind === 'numbered' ? `${Number(line.match(NUMBER)![1]) + 1}. ` : UNCHECKED
  return renumber(text.slice(0, at) + '\n' + next + text.slice(at), at + 1 + next.length)
}

/** Typing "- " or "* " at the start of a line makes a bullet. */
/** Backspace on a list marker (box, bullet, number) removes the whole marker, never leaving a lone box. */
export function listBackspace(text: string, start: number, end: number): { text: string; caret: number } | null {
  if (end - start !== 1) return null
  const [ls, le] = lineBounds(text, start)
  const length = prefixLength(text.slice(ls, le))
  if (!length || start < ls || end > ls + length) return null
  return renumber(text.slice(0, ls) + text.slice(ls + length), ls)
}

export function autoBullet(text: string, at: number): { text: string; caret: number } | null {
  const [s] = lineBounds(text, at)
  const before = text.slice(s, at)
  if (before !== '-' && before !== '*') return null
  return { text: text.slice(0, s) + BULLET + text.slice(at), caret: s + 2 }
}

export function checklistProgress(body: string) {
  const kinds = body.split('\n').map(lineKind).filter(isItem)
  return kinds.length ? { done: kinds.filter((k) => k === 'checked').length, total: kinds.length } : null
}

export const noteCopyText = (n: Note) => [n.title.trim(), linkExpanded(readableNote(n.body)).trim()].filter(Boolean).join('\n\n')

export function sortNotes(notes: Note[], sort: NotesSort) {
  return [...notes].sort((a, b) => {
    if (a.isPinned !== b.isPinned) return a.isPinned ? -1 : 1
    switch (sort) {
      default:
      case 'edited': return b.updatedAt - a.updatedAt
      case 'created': return b.createdAt - a.createdAt
      case 'title': return noteTitle(a).localeCompare(noteTitle(b), undefined, { sensitivity: 'base' })
    }
  })
}

// MARK: - Up Next (widget)

export type UpNextItem =
  | { kind: 'alarmSoon'; alarm: Alarm; date: number }
  | { kind: 'todo'; todo: Todo }
  | { kind: 'nextAlarm'; alarm: Alarm; date: number }

/** The widget layout (UpNext.layout): the next alarm on top (however far away), the rest below. */
export function upNextLayout(items: UpNextItem[], _now?: number): { alarm?: { alarm: Alarm; date: number }; rows: UpNextItem[] } {
  const index = items.findIndex((i) => i.kind === 'alarmSoon' || i.kind === 'nextAlarm')
  if (index === -1) return { rows: items }
  const featured = items[index] as { alarm: Alarm; date: number }
  return { alarm: { alarm: featured.alarm, date: featured.date }, rows: items.filter((_, n) => n !== index) }
}

/** How long before a ring the alarm shows in the widgets and can be dismissed (AlarmItem.dismissWindow). */
export const alarmWindow = (settings: Settings) => (settings.alarmWidgetHours ?? 12) * 3600_000

/** A to-do checked off this recently stays (shown checked) before leaving the widget. */
export const COMPLETED_LINGER = 1000

/** Alarms and to-dos only: timers have their own countdown on the lock screen and in the Dynamic Island. */
export function upNext(allAlarms: Alarm[], allTodos: Todo[], now: number, settings: Settings): UpNextItem[] {
  const headsUp = alarmWindow(settings) // alarms within the widget window can be dismissed
  const alarms = settings.widgetShowsAlarms ? allAlarms : []
  const todos = allTodos.filter((t) => (t.due === undefined ? settings.widgetShowsUntimedTodos : settings.widgetShowsTimedTodos))
  const result: UpNextItem[] = []
  const soonIDs = new Set<string>()
  const urgent: { date: number; item: UpNextItem }[] = []
  for (const a of alarms.filter((x) => x.isEnabled)) {
    {
      // A dismissed ring is skipped by nextFire, so it simply disappears.
      const t = nextFire(a, now)
      if (t !== undefined && t - now <= headsUp) {
        urgent.push({ date: t, item: { kind: 'alarmSoon', alarm: a, date: t } })
        soonIDs.add(a.id)
      }
    }
  }
  result.push(...urgent.sort((x, y) => x.date - y.date).map((x) => x.item))

  const justDone = (t: Todo) => t.isDone && t.completedAt !== undefined && now - t.completedAt < COMPLETED_LINGER
  const byID = new Map(todos.map((t) => [t.id, t]))
  // Just-checked-off to-dos keep their place (sorted as if open) and show their check for a moment.
  // Classify as if still open; show the real (checked) to-do.
  // In the To-Do tab's order: no deadline first (your order), then deadlines soonest first.
  const sections = todoSections(todos.filter((t) => !t.isDone || justDone(t)).map((t) => ({ ...t, isDone: false })))
  const real = (t: Todo) => ({ kind: 'todo' as const, todo: byID.get(t.id)! })
  result.push(...[...sections.todos, ...sections.deadlines].map(real))

  // Alarms further away than the widget window don't show.
  void soonIDs
  return result
}

// Searching notes (NoteSearch in App/Notes/Note.swift): exact matches (ignoring case and accents)
// first; if no note matches exactly, each word may be a letter off (two for long words).
export interface SearchHit { snippet: string; highlight?: [number, number]; titleHighlight?: [number, number] }
const fold = (s: string) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '')
const searchableBody = (n: Note) => linkExpanded(readableNote(n.body)).split('\n')
  .map((l) => l.slice(prefixLength(l)).trim()).filter((l) => l && l !== '[Image]').join(' · ')
function exactRange(query: string, text: string): [number, number] | undefined {
  const i = fold(text).indexOf(fold(query))
  return i < 0 ? undefined : [i, query.length]
}
function editDistance(a: string, b: string): number {
  const prev = Array.from({ length: b.length + 1 }, (_, j) => j)
  for (let i = 1; i <= a.length; i++) {
    let diag = prev[0]; prev[0] = i
    for (let j = 1; j <= b.length; j++) {
      const up = prev[j]
      prev[j] = Math.min(prev[j] + 1, prev[j - 1] + 1, diag + (a[i - 1] === b[j - 1] ? 0 : 1))
      diag = up
    }
  }
  return prev[b.length]
}
function fuzzyRange(query: string, text: string): [number, number] | undefined {
  const words = [...text.matchAll(/[\p{L}\p{N}']+/gu)].map((m) => ({ w: fold(m[0]), at: m.index ?? 0, len: m[0].length }))
  let first: [number, number] | undefined
  for (const q of query.match(/[\p{L}\p{N}']+/gu) ?? []) {
    const f = fold(q), allowed = f.length <= 3 ? 0 : f.length <= 6 ? 1 : 2
    const hit = words.find(({ w }) => w.startsWith(f) || editDistance(f, w) <= allowed || (w.length > f.length && editDistance(f, w.slice(0, f.length)) <= allowed))
    if (!hit) return undefined
    first ??= [hit.at, hit.len]
  }
  return first
}
function snippetAround(text: string, [at, len]: [number, number]): SearchHit {
  let start = Math.max(0, at - 25), end = Math.min(text.length, at + len + 60)
  if (start > 0) { const sp = text.slice(start, at).indexOf(' '); if (sp >= 0) start += sp + 1 }
  if (end < text.length) { const sp = text.slice(at + len, end).lastIndexOf(' '); if (sp >= 0) end = at + len + sp }
  const prefix = start > 0 ? '…' : '', suffix = end < text.length ? '…' : ''
  return { snippet: prefix + text.slice(start, end) + suffix, highlight: [prefix.length + at - start, len] }
}
export function searchNotes(notes: Note[], query: string): { note: Note; hit: SearchHit }[] {
  const q = query.trim()
  if (!q) return []
  const run = (fuzzy: boolean) => notes.flatMap((note) => {
    const find = (t: string) => (fuzzy ? fuzzyRange(q, t) : exactRange(q, t))
    const body = searchableBody(note), title = note.title.trim()
    const titleHighlight = title ? find(title) : undefined
    const inBody = find(body)
    if (inBody) return [{ note, hit: { ...snippetAround(body, inBody), titleHighlight } }]
    return titleHighlight ? [{ note, hit: { snippet: notePreview(note), titleHighlight } }] : []
  })
  const exact = run(false)
  return exact.length ? exact : run(true)
}

// MARK: Calculator (App/Calculator/Calculator.swift)

export type CalcOp = '+' | '−' | '×' | '÷'
export type CalcKey =
  | { digit: number } | 'decimal' | { op: CalcOp } | 'equals' | 'clear' | 'sign' | 'percent' | 'backspace'

export interface CalcState {
  pending: { number: number; op: CalcOp }[]
  entry: string
  expression: string
  isError: boolean
  activeOp: CalcOp | null
  typing: boolean
  showingResult: boolean
  repeatStep: { op: CalcOp; number: number } | null
}

export const newCalc = (): CalcState => ({ pending: [], entry: '0', expression: '', isError: false, activeOp: null, typing: false, showingResult: false, repeatStep: null })

/** A key typed on a keyboard, or null (CalculatorKey(keyboard:)). */
export function calcKeyFor(key: string): CalcKey | null {
  if (/^[0-9]$/.test(key)) return { digit: Number(key) }
  switch (key) {
    case '.': case ',': return 'decimal'
    case '+': return { op: '+' }
    case '-': return { op: '−' }
    case '*': case 'x': case 'X': return { op: '×' }
    case '/': return { op: '÷' }
    case '=': case 'Enter': return 'equals'
    case '%': return 'percent'
    case 'Backspace': case 'Delete': return 'backspace'
    case 'Escape': case 'c': case 'C': return 'clear'
  }
  return null
}

export const calcClearTitle = (c: CalcState) => (c.typing && c.entry !== '0' && c.entry !== '-0' ? 'C' : 'AC')
export const calcDisplay = (c: CalcState) => (c.isError ? 'Error' : calcGrouped(c.entry))
export const calcCopyText = (c: CalcState) => (c.isError ? '' : c.entry.endsWith('.') ? c.entry.slice(0, -1) : c.entry)

/** At most 12 significant digits; scientific (1.5e20) for huge or tiny numbers. */
export function calcFormat(value: number): string {
  if (!Number.isFinite(value)) return 'Error'
  if (value === 0) return '0'
  const magnitude = Math.abs(value)
  if (magnitude >= 1e15 || magnitude < 1e-9) {
    const [mantissa, exponent] = value.toExponential(5).split('e')
    return `${mantissa.replace(/\.?0+$/, '')}e${Number(exponent)}`
  }
  const integerDigits = magnitude >= 1 ? Math.floor(Math.log10(magnitude)) + 1 : 0
  const text = String(Number(value.toFixed(Math.max(0, Math.min(10, 12 - integerDigits)))))
  return text === '-0' ? '0' : text
}

export function calcGrouped(text: string): string {
  if (text.includes('e')) return text
  const negative = text.startsWith('-')
  const [whole, fraction] = (negative ? text.slice(1) : text).split('.')
  const grouped = whole.replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return (negative ? '-' : '') + grouped + (fraction !== undefined ? '.' + fraction : '')
}

const calcValue = (text: string) => Number(text.endsWith('.') ? text.slice(0, -1) : text) || 0
const calcDescribe = (terms: { number: number; op: CalcOp }[]) => terms.map((t) => `${calcGrouped(calcFormat(t.number))} ${t.op}`).join(' ')

/** × and ÷ before + and −; null when dividing by zero. */
export function calcEvaluate(terms: { number: number; op: CalcOp }[], last: number): number | null {
  const numbers = [...terms.map((t) => t.number), last]
  const sums = [numbers[0]]
  const signs: CalcOp[] = []
  for (let i = 0; i < terms.length; i++) {
    const next = numbers[i + 1]
    const op = terms[i].op
    if (op === '×') sums[sums.length - 1] *= next
    else if (op === '÷') { if (next === 0) return null; sums[sums.length - 1] /= next }
    else { signs.push(op); sums.push(next) }
  }
  let total = sums[0]
  signs.forEach((sign, i) => { total = sign === '+' ? total + sums[i + 1] : total - sums[i + 1] })
  // Round away binary leftovers (0.1 + 0.2), as the app's decimal math never has them.
  total = Number(total.toPrecision(15))
  return Number.isFinite(total) && Math.abs(total) < 1e100 ? total : null
}

/** One key press (Calculator.press). */
export function calcPress(state: CalcState, key: CalcKey): CalcState {
  let c = { ...state, pending: [...state.pending] }
  if (c.isError) {
    if (key === 'clear') return newCalc()
    if (typeof key === 'object' && 'digit' in key || key === 'decimal') c = newCalc()
    else return c
  }
  const startNumber = (text: string) => {
    if (c.showingResult) { c.pending = []; c.expression = ''; c.showingResult = false }
    c.entry = text; c.typing = true; c.activeOp = null
  }
  if (typeof key === 'object' && 'digit' in key) {
    const digit = String(key.digit)
    if (!c.typing) startNumber(digit)
    else if (c.entry === '0') c.entry = digit
    else if (c.entry === '-0') c.entry = '-' + digit
    else if (c.entry.replace(/\D/g, '').length < 15) c.entry += digit
  } else if (typeof key === 'object') {
    if (c.activeOp && c.pending.length) c.pending[c.pending.length - 1] = { ...c.pending[c.pending.length - 1], op: key.op }
    else c.pending.push({ number: calcValue(c.entry), op: key.op })
    c.activeOp = key.op; c.typing = false; c.showingResult = false
    c.expression = calcDescribe(c.pending)
  } else if (key === 'decimal') {
    if (!c.typing) startNumber('0.')
    else if (!c.entry.includes('.')) c.entry += '.'
  } else if (key === 'equals') {
    const number = calcValue(c.entry)
    let terms: { number: number; op: CalcOp }[]
    let last: number
    if (!c.pending.length) {
      if (!c.repeatStep) return c
      terms = [{ number, op: c.repeatStep.op }]; last = c.repeatStep.number
    } else {
      terms = c.pending; last = number
      c.repeatStep = { op: c.pending[c.pending.length - 1].op, number }
    }
    const result = calcEvaluate(terms, last)
    if (result === null) return { ...newCalc(), isError: true }
    c.expression = `${calcDescribe(terms)} ${calcGrouped(calcFormat(last))} =`
    c.pending = []; c.entry = calcFormat(result); c.typing = false; c.showingResult = true; c.activeOp = null
  } else if (key === 'clear') {
    if (calcClearTitle(c) === 'C') { c.entry = '0'; c.typing = false } else return newCalc()
  } else if (key === 'sign') {
    if (c.activeOp || (!c.typing && !c.showingResult && c.entry === '0')) startNumber('-0')
    else c.entry = c.entry.startsWith('-') ? c.entry.slice(1) : '-' + c.entry
  } else if (key === 'percent') {
    const number = calcValue(c.entry)
    const previous = c.pending[c.pending.length - 1]
    const result = previous && (previous.op === '+' || previous.op === '−') ? (previous.number * number) / 100 : number / 100
    c.entry = calcFormat(Number(result.toPrecision(15))); c.typing = false; c.activeOp = null
  } else if (key === 'backspace') {
    if (c.typing) {
      c.entry = c.entry.slice(0, -1)
      if (c.entry === '' ) c.entry = '0'
      else if (c.entry === '-') c.entry = '-0'
    }
  }
  return c
}

// MARK: Links (Shared/LinkText.swift): saved as "[link](address)", shown as a blue "link".

export const LINK_LABEL = 'link'
const LINK_OPEN = `[${LINK_LABEL}](`
export interface TextLink { start: number; end: number; labelStart: number; labelEnd: number; address: string }
export const linkToken = (address: string) => `${LINK_OPEN}${address})`

export function textLinks(text: string): TextLink[] {
  const out: TextLink[] = []
  let from = 0
  while (from < text.length) {
    const found = text.indexOf(LINK_OPEN, from)
    if (found < 0) break
    let i = found + LINK_OPEN.length, depth = 0, end = -1
    for (; i < text.length; i++) {
      const c = text[i]
      if (c === ' ' || c === '\n' || c === '\t') break
      if (c === '(') depth++
      if (c === ')') { if (depth === 0) { end = i; break } depth-- }
    }
    if (end > found + LINK_OPEN.length) {
      out.push({ start: found, end: end + 1, labelStart: found + 1, labelEnd: found + 1 + LINK_LABEL.length, address: text.slice(found + LINK_OPEN.length, end) })
      from = end + 1
    } else from = found + LINK_OPEN.length
  }
  return out
}

const rewriteLinks = (text: string, f: (l: TextLink) => string) => {
  let out = '', at = 0
  for (const l of textLinks(text)) { out += text.slice(at, l.start) + f(l); at = l.end }
  return out + text.slice(at)
}
export const linkDisplay = (text: string) => rewriteLinks(text, () => LINK_LABEL)
export const linkExpanded = (text: string) => rewriteLinks(text, (l) => l.address)

export function linkURL(address: string): string {
  const a = address.trim()
  if (/^[a-z][a-z0-9+.-]*:(?!\d)/i.test(a)) return a
  if (a.includes('@') && !a.includes('/')) return 'mailto:' + a
  return 'https://' + a
}

const TLDS = 'com|org|net|io|dev|app|co|edu|gov|me|ai|ly|gg|tv|uk|ca|de|fr|ru|us|info|xyz|so|to|fm|it|nl|es|jp|au|in|be|ch|se|pl|br|link|page|site|blog|news|shop'
const ADDRESS = new RegExp(`(?<![\\w@.\\-/])(?:(?:https?://|www\\.)[^\\s<>\\[\\]"'\`]+|[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\\.(?:${TLDS})(?![\\w\\-@])(?:[/?#:][^\\s<>\\[\\]"'\`]*)?)`, 'gi')

/** Web addresses written out (not already links), without trailing punctuation: [start, end]. */
export function textAddresses(text: string): [number, number][] {
  const existing = textLinks(text)
  const out: [number, number][] = []
  for (const m of text.matchAll(ADDRESS)) {
    const start = m.index ?? 0
    let end = start + m[0].length
    while (end > start) {
      const sub = text.slice(start, end), last = sub[sub.length - 1]
      const unbalanced = last === ')' && (sub.match(/\(/g)?.length ?? 0) < (sub.match(/\)/g)?.length ?? 0)
      if (!'.,;:!?'.includes(last) && !unbalanced) break
      end--
    }
    const sub = text.slice(start, end).toLowerCase()
    if (end - start <= 3 || sub.endsWith('://') || sub === 'www.') continue
    if (existing.some((l) => l.start < end && start < l.end)) continue
    out.push([start, end])
  }
  return out
}

export function linkify(text: string, alsoLinking: string[] = []): string {
  const ranges = textAddresses(text)
  const taken = textLinks(text).map((l) => [l.start, l.end] as [number, number])
  for (const a of alsoLinking) {
    if (!a) continue
    let from = 0
    for (let i = text.indexOf(a, from); i >= 0; i = text.indexOf(a, from)) {
      const r: [number, number] = [i, i + a.length]
      if (![...ranges, ...taken].some(([s, e]) => s < r[1] && r[0] < e)) ranges.push(r)
      from = r[1]
    }
  }
  let out = text
  for (const [s, e] of ranges.sort((a, b) => b[0] - a[0])) out = out.slice(0, s) + linkToken(text.slice(s, e)) + out.slice(e)
  return out
}

export function linkifyAddressEndingAt(offset: number, text: string): { text: string; growth: number } | null {
  const r = textAddresses(text).find(([, e]) => e === offset)
  if (!r) return null
  const token = linkToken(text.slice(r[0], r[1]))
  return { text: text.slice(0, r[0]) + token + text.slice(r[1]), growth: token.length - (r[1] - r[0]) }
}

export function makeLink(text: string, start: number, end: number): { text: string; caret: number } | null {
  if (end <= start || textLinks(text).some((l) => l.start < end && start < l.end)) return null
  const selected = text.slice(start, end)
  const address = selected.trim().split(/\s+/).filter(Boolean).join('%20')
  if (!address) return null
  const leading = selected.match(/^\s*/)![0], trailing = selected.match(/\s*$/)![0]
  const caret = start + leading.length + linkToken(address).length
  return { text: text.slice(0, start) + leading + linkToken(address) + trailing + text.slice(end), caret }
}

export const removeLink = (l: TextLink, text: string) => ({ text: text.slice(0, l.start) + l.address + text.slice(l.end), caret: l.start + l.address.length })

export const linkAt = (text: string, start: number, end: number) =>
  textLinks(text).find((l) => (start === end ? start >= l.start && start <= l.end : l.start < end && start < l.end))

export function linkCaret(at: number, previous: number | null, text: string): number | null {
  const l = textLinks(text).find((x) => at > x.start && at < x.end)
  if (!l) return null
  if (previous !== null) { if (previous <= l.start) return l.end; if (previous >= l.end) return l.start }
  return at - l.start <= l.end - at ? l.start : l.end
}

/** Deleting into a link takes it whole; typing inside one goes after it; a pasted address becomes a link. */
export function linkEdit(text: string, start: number, end: number, replacement: string): { text: string; caret: number } | null {
  let s = start, e = end
  if (end > start) for (const l of textLinks(text)) if (l.start < end && start < l.end && !(l.start >= start && l.end <= end)) { s = Math.min(s, l.start); e = Math.max(e, l.end) }
  if (end === start) { const inside = textLinks(text).find((l) => start > l.start && start < l.end); if (inside) s = e = inside.end }
  const insert = replacement.length > 1 ? linkify(replacement) : replacement
  if (s === start && e === end && insert === replacement) return null
  return { text: text.slice(0, s) + insert + text.slice(e), caret: s + insert.length }
}

// ---------- Voice input in notes (mirrors NoteDictation.swift) ----------

/** Where spoken words start: at the cursor while typing (replacing a selection), otherwise on a new line at the end. */
export function dictationAnchor(text: string, selection: [number, number] | null): { text: string; start: number; length: number } {
  if (selection && selection[0] <= text.length) {
    const [s, e] = [selection[0], Math.min(selection[1], text.length)]
    return { text: text.slice(0, s) + text.slice(e), start: s, length: 0 }
  }
  const base = text && !text.endsWith('\n') ? text + '\n' : text
  return { text: base, start: base.length, length: 0 }
}

/** `spoken` in place of the last update, with a space before it after a word and after it before a word. */
export function dictationInsert(spoken: string, text: string, start: number, length: number): { text: string; start: number; length: number } {
  start = Math.min(start, text.length)
  length = Math.max(0, Math.min(length, text.length - start))
  const words = spoken.trim()
  if (!words) return { text: text.slice(0, start) + text.slice(start + length), start, length: 0 }
  const before = text[start - 1] ?? ''
  const after = text[start + length] ?? ''
  let piece = words
  if (before && !/\s/.test(before) && !'([{"\''.includes(before)) piece = ' ' + piece
  if (after && !/\s/.test(after) && !'.,;:!?)]}'.includes(after)) piece += ' '
  return { text: text.slice(0, start) + piece + text.slice(start + length), start, length: piece.length }
}
