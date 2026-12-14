import type { Tab } from '../logic/store'
import { AlarmsTab } from '../tabs/AlarmsTab'
import { CalculatorTab } from '../tabs/CalculatorTab'
import { NotesTab } from '../tabs/NotesTab'
import { TimersTab } from '../tabs/TimersTab'
import { TodoTab } from '../tabs/TodoTab'

/** The app's tabs, in the iPhone tab bar and the Mac sidebar. */
export const TABS: { id: Tab; label: string; glyph: string }[] = [
  { id: 'alarms', label: 'Alarms', glyph: '⏰' },
  { id: 'timers', label: 'Timers', glyph: '⏱' },
  { id: 'todos', label: 'To-Do', glyph: '☑︎' },
  { id: 'notes', label: 'Notes', glyph: '🗒' },
  { id: 'calculator', label: 'Calculator', glyph: '±' },
]

export function TabScreen({ tab }: { tab: Tab }) {
  switch (tab) {
    case 'alarms': return <AlarmsTab />
    case 'timers': return <TimersTab />
    case 'todos': return <TodoTab />
    case 'notes': return <NotesTab />
    case 'calculator': return <CalculatorTab />
  }
}
