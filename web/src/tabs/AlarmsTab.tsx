import { useEffect, useState } from 'react'
import { SwipeRow } from '../components/SwipeRow'
import { BottomAction, Section, Sheet, Switch, TabHeader, TimeWheel } from '../components/ui'
import {
  ALARM_SOUNDS, alarmTitle, countdown, alarmWindow, dayDescription, nextAlarm, nextFire, repeatSummary, roundTo5, soundName, timeOf, timeParts, uid,
  weekdayInitial, type Alarm, type Weekday,
} from '../logic/model'
import { useWide } from '../logic/layout'
import { useStore } from '../logic/store'

const ORDER: Weekday[] = [1, 2, 3, 4, 5, 6, 7]

export function AlarmsTab() {
  const { data, update, now, pending, clearPending } = useStore()
  const [editing, setEditing] = useState<Alarm | 'new' | null>(null)
  // The Mac window (and iPad): a grid of cards, like the app in a wide window.
  const landscape = useWide()
  const headsUp = alarmWindow(data.settings) // the Dismiss card shows from the widget window on
  const next = nextAlarm(data.alarms, now)
  const sorted = [...data.alarms].sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute))

  // Opened from a widget tap or notification.
  useEffect(() => {
    if (pending?.tab !== 'alarms' || !pending.id) return
    const alarm = data.alarms.find((a) => a.id === pending.id)
    if (alarm) setEditing(alarm)
    clearPending()
  }, [pending, data.alarms, clearPending])

  const setAlarm = (id: string, change: (a: Alarm) => Alarm) =>
    update((d) => ({ ...d, alarms: d.alarms.map((a) => (a.id === id ? change(a) : a)) }))

  // Rings within the heads-up window. Once dismissed, a ring is skipped, so its card disappears.
  const soon = data.alarms.flatMap((a) => {
    const t = a.isEnabled ? nextFire(a, now) : undefined
    return t !== undefined && t - now <= headsUp ? [{ alarm: a, date: t }] : []
  })

  return (
    <>
      <TabHeader title="Alarms" tab="alarms" detail={next ? `Next in ${countdown(now, next.date)}` : null} />
      {data.alarms.length === 0 ? (
        <div className="empty-state"><div className="big">⏰</div><h3>No Alarms</h3></div>
      ) : (
        <>
          {soon.length > 0 && (
            <Section>
              {soon.map(({ alarm, date }) => (
                <div className="row" key={alarm.id}>
                  <div className="soon-icon">⏰</div>
                  <div className="grow">
                    <div style={{ fontWeight: 600 }}>{alarmTitle(alarm)}</div>
                    <div className="sub">{timeOf(date)} · in {countdown(now, date)}</div>
                  </div>
                  <button className="btn prominent small" onClick={() => setAlarm(alarm.id, (a) => a.weekdays.length ? { ...a, skippedOccurrence: date } : { ...a, isEnabled: false })}>Dismiss</button>
                </div>
              ))}
            </Section>
          )}
          {landscape ? (
            // Sideways: a grid of cards with big times instead of a long list (AlarmCard in the app).
            <div className="alarm-grid">
              {sorted.map((alarm) => {
                const p = timeParts(alarm.hour, alarm.minute)
                const fire = nextFire(alarm, now)
                return (
                  <div key={alarm.id} className={`alarm-card ${alarm.isEnabled ? '' : 'off'}`} onClick={() => setEditing(alarm)}>
                    {/* The time on the left with its switch right beside it. */}
                    <div className="alarm-card-top">
                      <div className="alarm-time">{p.time}<small>{p.period}</small></div>
                      <span onClick={(e) => e.stopPropagation()}>
                        <Switch label="Enabled" on={alarm.isEnabled} onChange={(v) => setAlarm(alarm.id, (a) => ({ ...a, isEnabled: v, skippedOccurrence: undefined }))} />
                      </span>
                    </div>
                    <div className="sub ellipsis">{[alarm.label.trim() || null, alarm.weekdays.length ? repeatSummary(alarm) : alarm.isEnabled && fire ? dayDescription(fire, now) : 'Once'].filter(Boolean).join(' · ')}</div>
                  </div>
                )
              })}
            </div>
          ) : (
          <Section>
            {sorted.map((alarm) => {
              const p = timeParts(alarm.hour, alarm.minute)
              const fire = nextFire(alarm, now)
              const sub = [alarm.label.trim() || null,
                alarm.weekdays.length ? repeatSummary(alarm) : alarm.isEnabled && fire ? dayDescription(fire, now) : 'Once'].filter(Boolean).join(', ')
              return (
                <SwipeRow key={alarm.id} className={`alarm-row ${alarm.isEnabled ? '' : 'off'}`} onClick={() => setEditing(alarm)}
                  trailing={{ label: 'Delete', color: 'var(--red)', onAction: () => update((d) => ({ ...d, alarms: d.alarms.filter((a) => a.id !== alarm.id) })) }}>
                  <div className="grow">
                    <div className="alarm-time">{p.time}<small>{p.period}</small></div>
                    <div className="sub ellipsis">{sub}</div>
                  </div>
                  <span onClick={(e) => e.stopPropagation()}>
                    <Switch label="Enabled" on={alarm.isEnabled} onChange={(v) => setAlarm(alarm.id, (a) => ({ ...a, isEnabled: v, skippedOccurrence: undefined }))} />
                  </span>
                </SwipeRow>
              )
            })}
          </Section>
          )}
        </>
      )}
      <BottomAction label="New Alarm" onClick={() => setEditing('new')} />
      {editing && <AlarmEditor alarm={editing === 'new' ? undefined : editing} onClose={() => setEditing(null)} />}
    </>
  )
}

function AlarmEditor({ alarm, onClose }: { alarm?: Alarm; onClose: () => void }) {
  const { update, now } = useStore()
  const start = new Date(roundTo5(now))
  const [draft, setDraft] = useState<Alarm>(alarm ?? {
    id: uid(), hour: start.getHours(), minute: start.getMinutes(), label: '', weekdays: [], isEnabled: true,
  })

  const [pickingSound, setPickingSound] = useState(false)
  const save = () => {
    const changed = !alarm || alarm.hour !== draft.hour || alarm.minute !== draft.minute || alarm.weekdays.join() !== draft.weekdays.join() || !alarm.isEnabled
    // A changed alarm is a new alarm: it forgets today's dismissal and can ring again today.
    const saved = { ...draft, isEnabled: true, skippedOccurrence: changed ? undefined : draft.skippedOccurrence }
    update((d) => ({ ...d, alarms: alarm ? d.alarms.map((a) => (a.id === saved.id ? saved : a)) : [...d.alarms, saved] }))
    onClose()
  }
  const toggleDay = (day: Weekday) =>
    setDraft((d) => ({ ...d, weekdays: d.weekdays.includes(day) ? d.weekdays.filter((x) => x !== day) : [...d.weekdays, day] }))
  const footer = draft.weekdays.length === 0 ? `Rings once at the next ${timeOf(new Date(2000, 0, 1, draft.hour, draft.minute).getTime())}.`
    : draft.weekdays.length === 7 ? 'Rings every day.' : `Rings: ${repeatSummary(draft)}.`

  return (
    <Sheet title={alarm ? 'Edit Alarm' : 'Add Alarm'} onClose={onClose}
      bottom={{ label: alarm ? '✓ Save' : '＋ Add Alarm', onClick: save }}>
      <TimeWheel hour={draft.hour} minute={draft.minute} onChange={(hour, minute) => setDraft((d) => ({ ...d, hour, minute }))} />
      <div style={{ height: 20 }} />
      <Section header="Repeat" footer={footer}>
        <div className="days">
          {ORDER.map((day) => (
            <button key={day} className={`day ${draft.weekdays.includes(day) ? 'on' : ''}`} onClick={() => toggleDay(day)}>{weekdayInitial(day)}</button>
          ))}
        </div>
      </Section>
      {/* Only when editing an alarm that rings once (not in Add Alarm). */}
      {alarm && draft.weekdays.length === 0 && (
        <Section footer={draft.deletesAfterRinging ? "Rings once, then it's removed from your alarms." : 'Rings once, then stays in your alarms, switched off.'}>
          <div className="row"><span className="grow">Delete After It Rings</span>
            <Switch label="Delete after it rings" on={!!draft.deletesAfterRinging} onChange={(v) => setDraft((d) => ({ ...d, deletesAfterRinging: v }))} /></div>
        </Section>
      )}
      <Section>
        <div className="row"><span>Label</span><input className="input right" placeholder="Alarm" value={draft.label} onChange={(e) => setDraft((d) => ({ ...d, label: e.target.value }))} /></div>
        <button className="row tappable" style={{ width: '100%', textAlign: 'left' }} onClick={() => setPickingSound(true)}>
          <span className="grow">Sound</span><span className="muted">{soundName(draft.sound)} ›</span>
        </button>
      </Section>
      {pickingSound && (
        <Sheet title="Sound" medium onClose={() => setPickingSound(false)} right={<button onClick={() => setPickingSound(false)}>Done</button>}>
          <Section footer="In the app, tapping a sound plays a few seconds of it. This preview stays silent.">
            {ALARM_SOUNDS.map((s) => (
              <button key={s.id} className="row tappable" style={{ width: '100%', textAlign: 'left' }} onClick={() => setDraft((d) => ({ ...d, sound: s.id }))}>
                <span className="grow">{s.name}</span>{(draft.sound ?? 'default') === s.id && <span className="orange">✓</span>}
              </button>
            ))}
          </Section>
        </Sheet>
      )}
      {alarm && (
        <Section>
          <button className="row tappable red" style={{ width: '100%', justifyContent: 'center' }}
            onClick={() => { update((d) => ({ ...d, alarms: d.alarms.filter((a) => a.id !== alarm.id) })); onClose() }}>Delete Alarm</button>
        </Section>
      )}
      <div className="section-footer" style={{ textAlign: 'center' }}>Preview only: alarms here never ring.</div>
    </Sheet>
  )
}

