import { useEffect, useRef, useState } from 'react'
import { Alert, TabHeader } from '../components/ui'
import { respond } from '../logic/assistant'
import { clock, durationName, uid } from '../logic/model'
import { useStore, type ChatMessage } from '../logic/store'

/** Sends a message to the canned assistant and records the reply + attachment events. */
export function useAsk() {
  const { data, update } = useStore()
  const latest = useRef(data)
  latest.current = data
  return (text: string): Promise<string> => new Promise((resolve) => {
    update((d) => ({ ...d, chat: [...d.chat, { id: uid(), role: 'user', text }] }))
    // A short "thinking" pause so the typing indicator can be reviewed.
    setTimeout(() => {
      const result = respond(text, latest.current, Date.now())
      update(() => ({ ...result.data, chat: [...result.data.chat, ...result.events, { id: uid(), role: 'assistant', text: result.reply }] }))
      resolve(result.reply)
    }, 650)
  })
}

export function TalkTab() {
  const { data, open, update, now } = useStore()
  const ask = useAsk()
  const [confirmClear, setConfirmClear] = useState(false)
  const [draft, setDraft] = useState('')
  const [live, setLive] = useState(false)
  const [thinking, setThinking] = useState(false)
  const bottom = useRef<HTMLDivElement>(null)

  useEffect(() => {
    // Scroll the phone's content only (not the browser page).
    const body = bottom.current?.closest('.app-body')
    body?.scrollTo({ top: body.scrollHeight, behavior: 'smooth' })
  }, [data.chat.length, thinking])

  const send = async () => {
    const text = draft.trim()
    if (!text) return
    setDraft('')
    setThinking(true)
    await ask(text)
    setThinking(false)
  }

  const wake = data.settings.wakeWordEnabled ? data.settings.wakeWord : null
  if (data.settings.previewTalkUnsupported) {
    // Switched off on devices that can't run the on-device model, and it says why.
    return (
      <>
        <TabHeader tab="talk" actions={[]} />
        <div className="talk-empty" style={{ paddingTop: 140 }}>
          <div className="big">📵</div>
          <h3>Not Available on This Device</h3>
          Ask Me Anything runs Apple Intelligence's on-device model, which this device can't run. It needs an iPhone 15 Pro or newer, or an iPad or Mac with an M-series chip. Everything else in Alarmie works as usual.
        </div>
      </>
    )
  }
  return (
    <>
      {/* Clear Conversation shares one pill with the settings button. */}
      <TabHeader tab="talk" actions={[{ icon: '⌫', label: 'Clear Conversation', disabled: data.chat.length === 0, onClick: () => setConfirmClear(true) }]} />
      {confirmClear && <Alert title="Clear this conversation?" message="All messages are removed and the assistant starts fresh." action="Clear"
        onCancel={() => setConfirmClear(false)} onConfirm={() => { update((d) => ({ ...d, chat: [] })); setConfirmClear(false) }} />}
      {/* Running timers, like notifications at the top of the screen. */}
      {/* Talk's own timers (set by asking), separate from the Timers tab. */}
      {(data.talkTimers ?? []).length > 0 && (
        <div className="timer-banners">
          {(data.talkTimers ?? []).map((t) => {
            const left = t.state === 'running' ? Math.max(0, (t.fireDate - now) / 1000) : t.remaining
            const setTimer = (change: 'pause' | 'resume' | 'cancel') => update((d) => ({
              ...d, talkTimers: (d.talkTimers ?? []).flatMap((x) => x.id !== t.id ? [x] : change === 'cancel' ? []
                : change === 'pause' ? [{ ...x, state: 'paused' as const, remaining: Math.max(0, (x.fireDate - Date.now()) / 1000) }]
                : [{ ...x, state: 'running' as const, fireDate: Date.now() + x.remaining * 1000 }]),
            }))
            return (
              <div className="timer-banner" key={t.id}>
                <span className="tb-icon">{t.state === 'ringing' ? '🔔' : '⏱'}</span>
                <div className="grow">
                  <div className="tb-title">{t.label || durationName(t.duration)}</div>
                  <div className={`tb-time ${t.state === 'ringing' ? 'orange' : ''}`}>{t.state === 'ringing' ? "Time's up" : t.state === 'paused' ? `Paused · ${clock(left)}` : clock(left - 0.05)}</div>
                </div>
                {t.state === 'running' && <button className="tb-btn" aria-label="Pause" onClick={(e) => { e.stopPropagation(); setTimer('pause') }}>❚❚</button>}
                {t.state === 'paused' && <button className="tb-btn" aria-label="Resume" onClick={(e) => { e.stopPropagation(); setTimer('resume') }}>▶</button>}
                <button className="tb-btn" aria-label={t.state === 'ringing' ? 'Stop' : 'Cancel'} onClick={(e) => { e.stopPropagation(); setTimer('cancel') }}>{t.state === 'ringing' ? '■' : '✕'}</button>
              </div>
            )
          })}
        </div>
      )}
      <div className="chat">
        {data.chat.length === 0 && !live && (
          <div className="talk-empty" style={{ paddingTop: 90 }}>
            <div className="big">〰︎</div>
            <h3>Ask Me Anything</h3>
          </div>
        )}
        {data.chat.map((m) => <Message key={m.id} message={m} onOpen={open} />)}
        {thinking && <div className="bubble assistant" style={{ letterSpacing: 2 }}>•••</div>}
        <div ref={bottom} style={{ height: 120 }} />
      </div>
      <div className="input-bar">
        {live && (
          <div className="live">
            <div className="orb" />
            <div className="grow">
              <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--secondary)' }}>{wake ? `Listening for “${wake}”…` : 'Listening…'}</div>
              <div style={{ fontSize: 14 }}>Preview: speech isn't simulated, type instead.</div>
            </div>
          </div>
        )}
        <div className="line">
          <input placeholder="Message" value={draft} onChange={(e) => setDraft(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && send()} />
          {draft.trim() && <button className="round" aria-label="Send" onClick={send}>↑</button>}
          <button className={`round ${live ? 'stop' : ''}`} aria-label={live ? 'Stop Live Talk' : 'Start Live Talk'} onClick={() => setLive(!live)}>{live ? '■' : '〰︎'}</button>
        </div>
      </div>
    </>
  )
}

function Message({ message, onOpen }: { message: ChatMessage; onOpen: (link: NonNullable<ChatMessage['link']>) => void }) {
  if (message.role === 'event') {
    // Like an attachment the assistant sent: left-aligned card, opens the item.
    const [title, ...rest] = message.text.split(' · ')
    const body = (
      <>
        <div className="tile">{message.icon}</div>
        <div><b>{title}</b>{rest.length > 0 && <span>{rest.join(' · ')}</span>}</div>
        {message.link && <span className="chev">›</span>}
      </>
    )
    return message.link
      ? <button className="attachment" onClick={() => onOpen(message.link!)}>{body}</button>
      : <div className="attachment">{body}</div>
  }
  return <div className={`bubble ${message.role}`}>{message.text}</div>
}
