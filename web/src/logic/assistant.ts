// A canned stand-in for the app's on-device assistant, just enough to exercise the chat UI.
// It is NOT the real model, which answers any question. Its only tools are its own timers: they
// live in the Talk tab (cards at the top), never in the Timers tab, and it can start, check,
// pause, resume, add time to and cancel them.
import { durationName, uid, type TimerItem } from './model'
import type { AppData, ChatMessage } from './store'

const UNITS = /(\d+)\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)\b/

function seconds(m: RegExpMatchArray): number {
  const n = Number(m[1])
  return m[2].startsWith('h') ? n * 3600 : m[2].startsWith('m') ? n * 60 : n
}

function title(t: TimerItem) { return t.label || `${durationName(t.duration)} timer` }

function left(t: TimerItem, now: number) {
  return t.state === 'running' ? Math.max(0, (t.fireDate - now) / 1000) : t.remaining
}

export function respond(input: string, data: AppData, now: number): { data: AppData; reply: string; events: ChatMessage[] } {
  const lower = input.trim().toLowerCase()
  const timers = data.talkTimers ?? []
  const done = (talkTimers: TimerItem[], reply: string) => ({ data: { ...data, talkTimers }, reply, events: [] })
  const aboutTimers = /\btimers?\b/.test(lower)

  // Which timers a request is about: a named one ("the pasta timer"), else all of them.
  const name = lower.match(/(?:the|my)\s+(\w+)\s+timer/)?.[1]
  const pick = () => timers.filter((t) => !name || ['my', 'the', 'all'].includes(name) || t.label.toLowerCase().includes(name))

  // Add time: "add 2 minutes to my timer"
  const extra = lower.match(UNITS)
  if (aboutTimers && /\b(add|extend|more)\b/.test(lower)) {
    const s = extra ? seconds(extra) : 60
    const matches = pick()
    if (!matches.length) return done(timers, 'No matching timer.')
    const ids = new Set(matches.map((t) => t.id))
    return done(timers.map((t) => !ids.has(t.id) ? t
      : t.state === 'running' ? { ...t, fireDate: t.fireDate + s * 1000, duration: t.duration + s }
      : t.state === 'paused' ? { ...t, remaining: t.remaining + s, duration: t.duration + s }
      : { ...t, state: 'running' as const, fireDate: now + s * 1000, remaining: s, duration: t.duration + s }),
    `Added ${durationName(s)} to ${matches.length === 1 ? title(matches[0]) : `${matches.length} timers`}.`)
  }

  // Start: "set a pasta timer for 9 minutes", "timer for 5 min"
  if (aboutTimers && extra && !/\b(pause|stop|cancel|resume)\b/.test(lower)) {
    const s = seconds(extra)
    const label = lower.match(/(?:a|an|the)?\s*(\w+)\s+timer/)?.[1]
    const named = label && !['a', 'set', 'start', 'new', 'me'].includes(label) ? label[0].toUpperCase() + label.slice(1) : ''
    const timer: TimerItem = { id: uid(), label: named, duration: s, state: 'running', fireDate: now + s * 1000, remaining: s }
    return done([...timers, timer], `Started a ${durationName(s)} timer${named ? ` called ${named}` : ''}. It's at the top of this chat.`)
  }

  // Pause, resume or cancel: "pause my timer", "cancel the pasta timer", "stop the timer" (ringing)
  const action = /\b(cancel|delete|clear|remove)\b/.test(lower) ? 'cancel'
    : /\b(resume|continue|unpause|restart)\b/.test(lower) ? 'resume'
    : /\bpause\b/.test(lower) ? 'pause'
    : /\bstop\b/.test(lower) ? (timers.some((t) => t.state === 'ringing') ? 'cancel' : 'pause')
    : null
  if (action && aboutTimers) {
    const matches = pick().filter((t) => action === 'pause' ? t.state === 'running' : action === 'resume' ? t.state === 'paused' : true)
    if (!matches.length) return done(timers, timers.length ? 'No matching timer.' : 'There are no timers running.')
    const ids = new Set(matches.map((t) => t.id))
    const next = timers.flatMap((t) => {
      if (!ids.has(t.id)) return [t]
      if (action === 'cancel') return []
      return action === 'pause'
        ? [{ ...t, state: 'paused' as const, remaining: left(t, now) }]
        : [{ ...t, state: 'running' as const, fireDate: now + t.remaining * 1000 }]
    })
    const verb = { pause: 'Paused', resume: 'Resumed', cancel: 'Cancelled' }[action]
    return done(next, `${verb} ${matches.map(title).join(', ')}.`)
  }

  // Check: "how long is left on my timer?"
  if (aboutTimers) {
    if (!timers.length) return done(timers, 'There are no timers running. Ask me to set one, like “set a pasta timer for 9 minutes”.')
    return done(timers, timers.map((t) => `${title(t)}: ${t.state === 'ringing' ? 'finished, ringing'
      : `${t.state === 'paused' ? 'paused, ' : ''}${durationName(Math.ceil(left(t, now)))} left`}`).join('\n'))
  }

  // Anything else: the real model answers any question; the preview can only fake it.
  return done(timers, 'In the app, Apple Intelligence answers this on your device. This web preview only fakes timers: try “set a pasta timer for 9 minutes”, “add 2 minutes”, “pause my timer” or “cancel it”.')
}
