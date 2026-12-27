import { useEffect, useState } from 'react'

const MAX = 500

/** "Enjoying Skip Alarm?" (App/Review). The app asks by itself after a few good moments, once it's been
 *  left alone for a bit; here a button in the page's header opens it. Nothing is sent. */
export function ReviewPrompt({ onClose }: { onClose: () => void }) {
  const [step, setStep] = useState<'ask' | 'feedback' | 'thanks' | 'rating'>('ask')
  const [text, setText] = useState('')
  useEffect(() => {
    if (step !== 'thanks') return
    const timer = window.setTimeout(onClose, 2000)
    return () => window.clearTimeout(timer)
  }, [step, onClose])

  // Apple's own pop-up, roughly.
  if (step === 'rating') return (
    <div className="alert-backdrop" onClick={onClose}>
      <div className="alert" role="alertdialog" aria-label="Apple's rating pop-up" onClick={(e) => e.stopPropagation()}>
        <div className="alert-text"><b>Enjoying Skip Alarm?</b><span>Tap a star to rate it on the App Store.</span>
          <span style={{ fontSize: 26, color: 'var(--blue)', letterSpacing: 4 }}>☆☆☆☆☆</span></div>
        <div className="alert-buttons"><button onClick={onClose}>Not Now</button></div>
      </div>
    </div>
  )
  return (
    <div className="sheet-backdrop" onClick={onClose}>
      <div className="sheet review-prompt" role="dialog" aria-label="Enjoying Skip Alarm?" onClick={(e) => e.stopPropagation()}>
        <div className="grabber" />
        {step === 'ask' && (
          <>
            <h3>Enjoying Skip Alarm?</h3>
            <p>Tell us either way. It takes a second.</p>
            <div className="review-answers">
              <button className="btn bordered" onClick={() => setStep('feedback')}>Not Really</button>
              <button className="btn prominent" onClick={() => setStep('rating')}>Yes, I Like It</button>
            </div>
          </>
        )}
        {step === 'feedback' && (
          <>
            <h3>What Could Be Better?</h3>
            <p>Tell us what you didn't like.</p>
            <textarea autoFocus rows={4} maxLength={MAX} placeholder="What didn't you like?" value={text} onChange={(e) => setText(e.target.value)} />
            <small>Sent without your name. Please leave out anything private.</small>
            <button className="btn prominent" disabled={!text.trim()} onClick={() => setStep('thanks')}>Send</button>
            <button className="orange" onClick={onClose}>Write an App Store Review</button>
          </>
        )}
        {step === 'thanks' && (
          <>
            <div className="review-check" aria-hidden>✓</div>
            <h3>Thank You</h3>
            <p>Your message helps make Skip Alarm better.</p>
          </>
        )}
      </div>
    </div>
  )
}
