import { useEffect, useState } from 'react'
import { TabHeader } from '../components/ui'
import { calcClearTitle, calcCopyText, calcDisplay, calcKeyFor, calcPress, newCalc, type CalcKey, type CalcState } from '../logic/model'

/** The keypad, row by row (CalculatorView.rows). */
const ROWS: CalcKey[][] = [
  ['clear', 'sign', 'percent', { op: '÷' }],
  [{ digit: 7 }, { digit: 8 }, { digit: 9 }, { op: '×' }],
  [{ digit: 4 }, { digit: 5 }, { digit: 6 }, { op: '−' }],
  [{ digit: 1 }, { digit: 2 }, { digit: 3 }, { op: '+' }],
  ['backspace', { digit: 0 }, 'decimal', 'equals'],
]

const label = (key: CalcKey, c: CalcState) => {
  if (typeof key === 'object') return 'digit' in key ? String(key.digit) : key.op
  return { decimal: '.', equals: '=', clear: calcClearTitle(c), sign: '±', percent: '%', backspace: '⌫' }[key]
}

/** Digits on cards; C ± % ⌫ orange on gray; operators and = solid orange (the one just pressed turns light). */
const kind = (key: CalcKey, c: CalcState) => {
  if (typeof key === 'object') return 'digit' in key ? 'digit' : c.activeOp === key.op ? 'op active' : 'op'
  if (key === 'decimal') return 'digit'
  if (key === 'equals') return 'op'
  return 'fn'
}

/** The Calculator tab (CalculatorView): expression and number on top, keypad below; the keyboard works too. */
export function CalculatorTab() {
  const [calc, setCalc] = useState<CalcState>(newCalc)
  const [copied, setCopied] = useState(false)
  const press = (key: CalcKey) => setCalc((c) => calcPress(c, key))

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || (e.target as HTMLElement).closest?.('input, textarea, select, [contenteditable]')) return
      const key = calcKeyFor(e.key)
      if (key) { e.preventDefault(); press(key) }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [])

  const copy = () => {
    if (calc.isError) return
    navigator.clipboard?.writeText(calcCopyText(calc)).catch(() => {})
    setCopied(true)
    setTimeout(() => setCopied(false), 1200)
  }

  return (
    <div className="calc-tab">
      <TabHeader title="Calculator" tab="calculator"
        actions={[{ icon: copied ? '✓' : '⧉', label: 'Copy Result', disabled: calc.isError, onClick: copy }]} />
      <div className="calc">
        <div className="calc-display">
          <div className="calc-expression">{calc.expression || ' '}</div>
          <div className={`calc-number ${calc.isError ? 'red' : ''}`} style={{ fontSize: Math.min(76, 760 / Math.max(10, calcDisplay(calc).length)) }}>
            {calcDisplay(calc)}
          </div>
        </div>
        <div className="calc-keys">
          {ROWS.flat().map((key, i) => (
            <button key={i} className={`calc-key ${kind(key, calc)}`} onClick={() => press(key)}>{label(key, calc)}</button>
          ))}
        </div>
      </div>
    </div>
  )
}
