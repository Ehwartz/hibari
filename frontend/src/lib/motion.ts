import { type CSSProperties, useEffect, useState } from 'react'

/** The user asked the system for less motion: skip movement animations. */
export const reducedMotion = () => typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches

/** Delay for a `.reveal` / `.pop` element (CSS animations in index.css). */
export const delay = (ms: number) => ({ '--d': `${Math.round(ms)}ms` }) as CSSProperties

/** A number that counts up from 0 to `target`, starting after `wait` ms (at once with reduced motion). */
export function useCountUp(target: number, wait: number, ms = 650): number {
  const [v, setV] = useState(() => (reducedMotion() ? target : 0))
  useEffect(() => {
    if (reducedMotion()) {
      const id = requestAnimationFrame(() => setV(target))
      return () => cancelAnimationFrame(id)
    }
    let id = 0
    const start = performance.now() + wait
    // one clock for the start and the steps (a frame's timestamp can run on another timeline)
    const step = () => {
      const p = Math.min(1, Math.max(0, (performance.now() - start) / ms))
      setV(Math.round(target * (1 - (1 - p) ** 3)))
      if (p < 1) id = requestAnimationFrame(step)
    }
    id = requestAnimationFrame(step)
    return () => cancelAnimationFrame(id)
  }, [target, wait, ms])
  return v
}
