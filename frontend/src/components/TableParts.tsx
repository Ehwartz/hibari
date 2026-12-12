import { useLayoutEffect, useRef, useState } from 'react'
import { DANGER_SIDES, DANGER_TRACK } from '../lib/danger'
import type { Meld, RiverTile } from '../lib/table'
import { type Tile as TileT, kind } from '../lib/tiles'
import type { Wait } from '../lib/waits'
import { reducedMotion } from '../lib/motion'
import { Tile } from './Tile'

interface RiverProps {
  river: RiverTile[]
  w: number
  lastIndex: number | null
  /** Review mode: tsumogiri tiles dark, tedashi tiles light. */
  showTsumogiri?: boolean
  /** Tiles to mark (same kind as the tile under the mouse in your hand). */
  mark?: (t: TileT) => boolean
}

export function River({ river, w, lastIndex, showTsumogiri, mark }: RiverProps) {
  const rows: RiverTile[][] = []
  for (let i = 0; i < river.length; i += 6) rows.push(river.slice(i, i + 6))
  return (
    <div className="flex flex-col gap-[3px]">
      {rows.map((row, r) => (
        <div key={r} className="flex items-end gap-px">
          {row.map((t, c) => {
            const i = r * 6 + c
            // the newest discard flies in from the hand: Table finds it by data-newest and animates it
            const newest = i === river.length - 1
            return (
              <div
                key={i}
                data-newest={newest || undefined}
                className={`relative ${i === lastIndex ? 'last-discard' : ''} ${t.called ? 'opacity-45' : ''}`}
                title={showTsumogiri ? (t.tsumogiri ? '摸切' : '手切') : undefined}
              >
                <Tile tile={t.pai} w={w} sideways={t.riichi} dim={showTsumogiri && t.tsumogiri} mark={mark?.(t.pai)} />
              </div>
            )
          })}
        </div>
      ))}
    </div>
  )
}

/** Tiles of a meld in display order, with the called tile sideways (Tenhou layout). */
function meldTiles(m: Meld, actor: number): { tile: TileT; sideways?: boolean; back?: boolean; stacked?: TileT }[] {
  if (m.type === 'ankan') {
    const [a, b, c, d] = m.consumed
    return [{ tile: a, back: true }, { tile: b }, { tile: c }, { tile: d, back: true }]
  }
  const rel = ((m.target ?? actor) - actor + 4) % 4 // 3 = kamicha (left), 2 = toimen, 1 = shimocha (right)
  const called = m.type === 'kakan' ? m.calledPai! : m.pai!
  const own = m.type === 'kakan' ? m.consumed.filter((_, i) => i < 2) : m.consumed
  const tiles: { tile: TileT; sideways?: boolean; stacked?: TileT }[] = own.map((t) => ({ tile: t }))
  const calledTile = { tile: called, sideways: true, stacked: m.type === 'kakan' ? m.pai! : undefined }
  const pos = rel === 3 ? 0 : rel === 2 ? 1 : tiles.length
  tiles.splice(pos, 0, calledTile)
  return tiles
}

export function Melds({ melds, actor, w, mark }: { melds: Meld[]; actor: number; w: number; mark?: (t: TileT) => boolean }) {
  const h = Math.round((w * 4) / 3)
  // A new call: the new set (drawn first, next to the hand) slides in from the hand's side and its
  // called tile pops; a kakan drops the added tile onto its pon. Only for exactly one new set or one
  // upgrade since the last render, so replay jumps and the result screen don't animate every set.
  const box = useRef<HTMLDivElement>(null)
  const was = useRef<Meld['type'][] | null>(null)
  useLayoutEffect(() => {
    const types = melds.map((m) => m.type)
    const prev = was.current
    was.current = types
    if (!prev || !box.current || reducedMotion()) return
    const ease = 'cubic-bezier(.2,.7,.3,1)'
    if (types.length === prev.length + 1) {
      const set = box.current.querySelector<HTMLElement>(`[data-meld="${types.length - 1}"]`)
      set?.animate([{ transform: `translateX(${-w * 2}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 300, easing: ease })
      set
        ?.querySelector<HTMLElement>('[data-called]')
        ?.animate([{ transform: 'scale(1.35)' }, { transform: 'scale(1)' }], { duration: 380, delay: 120, easing: 'cubic-bezier(.2,1.5,.4,1)', fill: 'backwards' })
    } else if (types.length === prev.length) {
      const k = types.findIndex((t, i) => t === 'kakan' && prev[i] === 'pon')
      box.current
        .querySelector<HTMLElement>(`[data-meld="${k}"] [data-stacked]`)
        ?.animate([{ transform: `translateY(${-h}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 280, easing: ease })
    }
  })
  return (
    <div ref={box} className="flex items-end gap-2">
      {melds
        .map((m, i) => ({ m, i }))
        .reverse()
        .map(({ m, i }) => (
        <div key={i} data-meld={i} className="flex items-end gap-px">
          {meldTiles(m, actor).map((t, j) =>
            t.stacked ? (
              <div key={j} className="flex flex-col" style={{ marginTop: -h * 0.1 }}>
                <div data-stacked>
                  <Tile tile={t.stacked} w={w} sideways mark={mark?.(t.stacked)} />
                </div>
                <div style={{ marginTop: -Math.round(w / 14) }}>
                  <Tile tile={t.tile} w={w} sideways mark={mark?.(t.tile)} />
                </div>
              </div>
            ) : t.sideways ? (
              <div key={j} data-called>
                <Tile tile={t.tile} w={w} sideways back={t.back} mark={!t.back && mark?.(t.tile)} />
              </div>
            ) : (
              <Tile key={j} tile={t.tile} w={w} back={t.back} mark={!t.back && mark?.(t.tile)} />
            ),
          )}
        </div>
      ))}
    </div>
  )
}

/** Extra per-tile info for the own hand (review / danger). */
export interface TileInfo {
  prob?: number // Mortal's probability of discarding this tile
  text?: string // label shown instead of the probability (e.g. the q-gap)
  best?: boolean // Mortal's top choice
  actual?: boolean // the tile actually discarded: its label reads 「你 …」
  risks?: number[] // deal-in risk vs 上家 / 对家 / 下家 (0..1)
  waits?: Wait[] // discarding this tile leaves the hand tenpai on these (听牌提示)
  waitsFuriten?: boolean // ... and that hand is furiten at once (a wait is in your river)
}

/** Wait tiles with the copies left under each (0 in red); `dim`: kinds that can't be ronned (no yaku). */
export function WaitTiles({ waits, w = 26, dim }: { waits: Wait[]; w?: number; dim?: Set<number> }) {
  return (
    <>
      {waits.map((x) => (
        <div key={x.tile} className={`flex flex-col items-center gap-0.5 ${dim?.has(kind(x.tile)) ? 'opacity-40' : ''}`}>
          <Tile tile={x.tile} w={w} />
          <span className={`num text-[12px] leading-none font-bold ${x.left ? 'text-white' : 'text-rose-400'}`}>{x.left}</span>
        </div>
      ))}
    </>
  )
}

/** x of `el` in `root`'s layout (offsetLeft summed up the offsetParent chain; `root` is positioned). */
function layoutX(el: HTMLElement, root: HTMLElement | null): number {
  let x = 0
  for (let e: Element | null = el; e && e !== root && e instanceof HTMLElement; e = e.offsetParent) x += e.offsetLeft
  return x
}

/** Risk at which a danger bar is full. */
const RISK_FULL = 0.15

/** The tile leaving the hand during a discard: a hand index, or the separate drawn tile. */
export type Leaving = { from: number | 'drawn'; key: number }

interface HandProps {
  hand: TileT[]
  drawn: TileT | null
  w: number
  hidden?: boolean
  leaving?: Leaving | null
  /** Tiles that may be discarded now; undefined = not discarding. */
  discardable?: Set<TileT>
  hover?: TileT | null
  /** `slot`: the clicked hand index (undefined for the drawn tile), so the animation leaves from that copy. */
  onDiscard?: (tile: TileT, fromDrawn: boolean, slot?: number) => void
  info?: (tile: TileT, fromDrawn: boolean) => TileInfo | undefined
  /** Manual arrangement (auto-sort off): drag hand tile `from` so it ends up at index `to`. */
  onReorder?: (from: number, to: number) => void
  /** Deal animation: tile i appears after this many ms (keyed so a new deal restarts it). */
  deal?: { key: number; delay: (i: number) => number }
  /** The tile under the mouse (null when it leaves the hand). */
  onHoverTile?: (t: TileT | null) => void
  /** 铳牌: tile kinds someone else could ron (red tint). */
  dealIn?: Set<number>
}

export function Hand({ hand, drawn, w, hidden, leaving, discardable, hover, onDiscard, info, onReorder, deal, onHoverTile, dealIn }: HandProps) {
  // drag & drop arrangement: `drag` = index being dragged, `drop` = insertion point (0..n)
  const [drag, setDrag] = useState<number | null>(null)
  const [drop, setDrop] = useState<number | null>(null)
  const sortable = !!onReorder && !leaving
  const dragProps = (i: number) =>
    sortable
      ? {
          draggable: true,
          onDragStart: (e: React.DragEvent) => {
            setDrag(i)
            e.dataTransfer.effectAllowed = 'move'
          },
          onDragOver: (e: React.DragEvent) => {
            if (drag === null) return
            e.preventDefault()
            const box = (e.currentTarget as HTMLElement).getBoundingClientRect()
            setDrop(e.clientX < box.left + box.width / 2 ? i : i + 1)
          },
          onDrop: (e: React.DragEvent) => {
            e.preventDefault()
            if (drag !== null && drop !== null) {
              const to = drop > drag ? drop - 1 : drop
              if (to !== drag) onReorder!(drag, to)
            }
            setDrag(null)
            setDrop(null)
          },
          onDragEnd: () => {
            setDrag(null)
            setDrop(null)
          },
        }
      : {}
  const marker = (at: number) =>
    drag !== null && drop === at && drop !== drag && drop !== drag + 1 ? (
      <div className="pointer-events-none absolute top-0 bottom-0 w-[3px] rounded-full bg-amber-300" style={{ left: -3 }} />
    ) : null
  const decorate = (el: React.ReactElement, i: TileInfo | undefined, key: string) => {
    if (!i) return el
    const title = i.risks
      ? DANGER_SIDES.map((s, j) => `${s.label} ${(i.risks![j] * 100).toFixed(1)}%`).join('  ')
      : undefined
    return (
      <div key={key} className="group relative" title={title}>
        {el}
        {i.waits && (
          <>
            {/* 听牌提示: the tile has a green edge (Tile `wait`); the waits show while the mouse is on it */}
            <div
              className={`pointer-events-none absolute bottom-full left-1/2 z-30 mb-7 hidden -translate-x-1/2 items-end gap-2 rounded-lg bg-[#08140f]/95 px-2.5 py-2 shadow-xl group-hover:flex ${i.waitsFuriten ? 'ring-[1.5px] ring-rose-600' : 'ring-1 ring-emerald-400/50'}`}
            >
              <WaitTiles waits={i.waits} />
              {i.waitsFuriten && (
                <span className="self-center rounded-md bg-rose-600 py-0.5 pr-1.5 pl-2 text-[12px] font-bold tracking-[0.15em] whitespace-nowrap text-white">振听</span>
              )}
            </div>
          </>
        )}
        {i.prob !== undefined && (
          <div
            className={`pointer-events-none absolute bottom-full left-1/2 mb-1 -translate-x-1/2 rounded px-1 num text-[11px] whitespace-nowrap ${i.best ? 'bg-amber-400 font-bold text-black' : i.actual ? 'bg-white font-bold text-black' : 'bg-black/65 text-white/85'}`}
          >
            {i.actual && '你 '}
            {i.text ?? `${Math.round(i.prob * 100)}%`}
          </div>
        )}
        {i.risks && (
          <div className="absolute top-full right-0 left-0 mt-1 flex flex-col gap-[2px] rounded-sm p-[2px]" style={{ background: DANGER_TRACK }}>
            {i.risks.map((r, j) => (
              <div
                key={j}
                className="h-[3px] rounded-full"
                style={{ width: `${Math.min(100, (r / RISK_FULL) * 100)}%`, background: DANGER_SIDES[j].color }}
              />
            ))}
          </div>
        )}
      </div>
    )
  }
  // two copies of the tile you discarded from the hand: tag only one (the rightmost) 「你」
  let lastActual = -1
  if (info && !hidden) hand.forEach((t, j) => info(t, false)?.actual && (lastActual = j))
  const tile = (t: TileT, key: string, fromDrawn: boolean, slot: number | 'drawn') => {
    const can = discardable?.has(t)
    if (leaving && leaving.from === slot) {
      // keeps its slot (you see where it left from) but is invisible: the river copy flies from here
      return (
        <div key={`${key}-${leaving.key}`} data-leaving={leaving.key} className="invisible">
          <Tile tile={t} w={w} back={hidden} />
        </div>
      )
    }
    let i = hidden ? undefined : info?.(t, fromDrawn)
    if (i?.actual && slot !== 'drawn' && slot !== lastActual) i = { ...i, actual: false }
    return decorate(
      <Tile
        key={key}
        tile={t}
        w={w}
        back={hidden}
        dim={discardable !== undefined && !can}
        highlight={hover === t}
        deal={!hidden && t !== '?' && !!dealIn?.has(kind(t))}
        wait={!!i?.waits}
        hoverable={!hidden && onDiscard !== undefined}
        onClick={can && onDiscard ? () => onDiscard(t, fromDrawn, slot === 'drawn' ? undefined : slot) : undefined}
      />,
      i,
      key,
    )
  }
  // Rearranging (a discard closes the gap, the drawn tile joins, a call takes tiles): tiles slide from
  // where they were. Each tile gets an id (its kind + which copy), so React keeps the same element
  // for it. Positions are layout positions within the hand (offsetLeft summed up to the hand's root),
  // which the stage scale, hover lifts and running animations don't change. A single offsetLeft is
  // not enough: while the drawn slot slides in, its transform makes it the tile's offsetParent.
  const flip = !hidden && !deal && !sortable
  const ids: string[] = []
  const seen = new Map<string, number>()
  for (const t of drawn !== null ? [...hand, drawn] : hand) {
    const n = seen.get(t) ?? 0
    seen.set(t, n + 1)
    ids.push(`${t}#${n}`)
  }
  const els = useRef(new Map<string, HTMLElement>())
  const before = useRef(new Map<string, number>())
  const reg = (id: string) => (el: HTMLElement | null) => {
    if (el) els.current.set(id, el)
    else els.current.delete(id)
  }
  // A new draw (the drawn slot was empty at the last render): the tile slides in from the table's
  // centre (local -y in every seat's frame). Its id may match a tile that was elsewhere a moment ago
  // (you just discarded the same kind), so it is left out of the slides below.
  const slot = useRef<HTMLDivElement>(null)
  const root = useRef<HTMLDivElement>(null)
  const hadDrawn = useRef(drawn !== null)
  useLayoutEffect(() => {
    const newDraw = drawn !== null && !hadDrawn.current && !deal
    hadDrawn.current = drawn !== null
    const still = !reducedMotion()
    if (newDraw && still)
      slot.current?.animate(
        [
          { transform: `translateY(${-Math.round(w * 0.9)}px)`, opacity: 0 },
          { transform: 'none', opacity: 1 },
        ],
        { duration: 200, easing: 'cubic-bezier(.2,.7,.3,1)' },
      )
    const now = new Map<string, number>()
    if (flip) els.current.forEach((el, id) => now.set(id, layoutX(el, root.current)))
    if (flip && still)
      now.forEach((x, id) => {
        if (newDraw && id === ids[hand.length]) return
        const was = before.current.get(id)
        const dx = was === undefined ? 0 : was - x
        if (Math.abs(dx) < 1 || Math.abs(dx) >= w * 15) return
        const el = els.current.get(id)!
        if (Math.abs(dx) <= w * 1.5) {
          // a neighbour closing a gap: a plain slide
          el.animate([{ transform: `translateX(${dx}px)` }, { transform: 'none' }], { duration: 220, easing: 'cubic-bezier(.2,.7,.3,1)' })
          return
        }
        // a longer move (the drawn tile going to its place): lift it over the others, on top of them
        el.style.position = 'relative'
        el.style.zIndex = '2'
        const lift = -Math.round(w * 0.45)
        el.animate(
          [
            { transform: `translate(${dx}px, 0)` },
            { transform: `translate(${dx * 0.5}px, ${lift}px)`, offset: 0.45 },
            { transform: 'none' },
          ],
          { duration: 320, easing: 'ease-in-out' },
        ).onfinish = () => {
          el.style.position = ''
          el.style.zIndex = ''
        }
      })
    before.current = now
  })

  // which tile is under the mouse (tiles carry data-tile), for the same-kind marks on the table
  const hoverProps =
    onHoverTile && !hidden
      ? {
          onMouseOver: (e: React.MouseEvent) =>
            onHoverTile((e.target as HTMLElement).closest<HTMLElement>('[data-tile]')?.dataset.tile ?? null),
          onMouseLeave: () => onHoverTile(null),
        }
      : {}
  return (
    <div ref={root} className="relative flex items-end" {...hoverProps}>
      <div className="flex items-end gap-[2px]">
        {hand.map((t, i) =>
          deal ? (
            <div key={`deal${deal.key}-${i}`} className="deal-in" style={{ animationDelay: `${deal.delay(i)}ms` }}>
              {tile(t, `h${i}`, false, i)}
            </div>
          ) : sortable ? (
            <div key={`d${i}`} className={`relative ${drag === i ? 'opacity-40' : ''} cursor-grab`} {...dragProps(i)}>
              {marker(i)}
              {tile(t, `h${i}`, false, i)}
              {i === hand.length - 1 && drop === hand.length && drag !== null && drag !== hand.length - 1 && (
                <div className="pointer-events-none absolute top-0 bottom-0 w-[3px] rounded-full bg-amber-300" style={{ right: -3 }} />
              )}
            </div>
          ) : flip ? (
            <div key={ids[i]} ref={reg(ids[i])}>
              {tile(t, `h${i}`, false, i)}
            </div>
          ) : (
            tile(t, `h${i}`, false, i)
          ),
        )}
      </div>
      {/* the drawn slot always takes space, so the hand doesn't shift on draw / discard */}
      <div ref={slot} style={{ marginLeft: w * 0.35, minWidth: w }}>
        {drawn !== null &&
          (flip ? (
            <div key={ids[hand.length]} ref={reg(ids[hand.length])}>
              {tile(drawn, 'drawn', true, 'drawn')}
            </div>
          ) : (
            tile(drawn, 'drawn', true, 'drawn')
          ))}
      </div>
    </div>
  )
}
