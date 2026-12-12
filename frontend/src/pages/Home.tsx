import { useEffect, useState } from 'react'
import { ChartColumn, Crosshair, Medal, Play, ScrollText, ShieldAlert, Trophy } from 'lucide-react'
import type { LucideIcon } from 'lucide-react'
import { Card, ErrorBox, Shell } from '../components/Shell'
import { Tile } from '../components/Tile'
import { type GameMeta, type StatValues, api, createGame } from '../lib/api'
import type { Tile as TileT } from '../lib/tiles'
import { RankBadge, formatDate } from './Logs'

const pct = (v: number | null | undefined) => (v === null || v === undefined ? '—' : `${(v * 100).toFixed(1)}%`)

// the hero's tiles: one-bamboo carries the bird (like the logo), then a little hand
const HERO_TILES: { t: TileT; x: number; y: number; r: number }[] = [
  { t: '1s', x: 108, y: 8, r: 6 },
  { t: '5mr', x: 54, y: 24, r: -4 },
  { t: 'C', x: 158, y: 40, r: 14 },
  { t: '7p', x: 6, y: 52, r: -14 },
]

/** Start page: a hero with quick start, headline numbers, recent form, recent games. */
export function Home() {
  const [name, setName] = useState<string | null>(null)
  const [games, setGames] = useState<GameMeta[] | null>(null)
  const [stat, setStat] = useState<StatValues | null>(null)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    api
      .settings()
      .then((s) => setName(s.player_name))
      .catch((e) => setError(`无法连接后端：${e.message}`))
    api
      .logs()
      .then((r) => setGames(r.games.filter((g) => g.finished)))
      .catch(() => setGames([]))
    api
      .stats()
      .then((r) => setStat(r.stat))
      .catch(() => setStat(null))
  }, [])

  const start = async (length: 'hanchan' | 'tonpuu') => {
    setBusy(length)
    setError(null)
    try {
      location.hash = `#/play/${await createGame({ length })}`
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      setBusy(null)
    }
  }

  // games you played yourself (fully AI-played ones are left out, as in the stats)
  const mine = games?.filter((g) => g.autoplay !== 'full') ?? null
  const form = mine?.slice(0, 20).reverse() ?? []

  return (
    <Shell title="">
      {error && (
        <div className="mb-4">
          <ErrorBox message={error} />
        </div>
      )}

      {/* hero: greeting, quick start, a few tiles on the cloth */}
      <div className="felt relative overflow-hidden rounded-[18px] px-8 py-7 ring-1 ring-white/10">
        <div className="relative z-[1] max-w-[560px]">
          <div className="text-[13px] tracking-[0.2em] text-emerald-200/70">雲雀 · AI 麻雀训练场</div>
          <h1 className="mt-1.5 text-[30px] font-bold tracking-wide">{name ? `${games?.length ? '欢迎回来' : '欢迎'}，${name}` : '欢迎'}</h1>
          <p className="mt-1.5 text-[14px] leading-relaxed text-white/65">和三家 AI 对局；每局自动保存牌谱，随时回放、让 AI 复盘你的每一个决策。</p>
          <div className="mt-5 flex gap-3">
            <button
              onClick={() => start('hanchan')}
              disabled={busy !== null}
              className="btn-primary flex items-center gap-2 rounded-xl px-6 py-3 text-[17px]"
            >
              <Play size={17} fill="currentColor" />
              {busy === 'hanchan' ? '准备中…' : '开始半庄'}
            </button>
            <button
              onClick={() => start('tonpuu')}
              disabled={busy !== null}
              className="rounded-xl bg-white/10 px-6 py-3 text-[17px] font-semibold ring-1 ring-white/15 transition hover:bg-white/15 disabled:opacity-50"
            >
              {busy === 'tonpuu' ? '准备中…' : '东风战'}
            </button>
          </div>
        </div>
        <div className="pointer-events-none absolute top-1/2 right-10 h-[150px] w-[230px] -translate-y-1/2" aria-hidden>
          {HERO_TILES.map(({ t, x, y, r }) => (
            <div key={t} className="absolute drop-shadow-[0_10px_14px_rgba(0,0,0,.35)]" style={{ left: x, top: y, transform: `rotate(${r}deg)` }}>
              <Tile tile={t} w={52} />
            </div>
          ))}
        </div>
      </div>

      <div className="mt-5 grid grid-cols-4 gap-4">
        <Headline icon={ChartColumn} label="已完成对局" value={stat?.game != null ? String(stat.game) : '0'} />
        <Headline icon={Medal} label="平均顺位" value={stat?.avg_rank != null ? stat.avg_rank.toFixed(2) : '—'} />
        <Headline icon={Trophy} label="和了率" value={pct(stat?.agari_rate)} />
        <Headline icon={ShieldAlert} label="放铳率" value={pct(stat?.houjuu_rate)} />
      </div>

      {form.length > 0 && (
        <Card className="mt-5">
          <div className="flex items-baseline gap-2">
            <span className="text-[14px] font-semibold">近期顺位</span>
            <span className="text-[12px] text-white/45">最近 {form.length} 局，左旧右新</span>
            <span className="flex-1" />
            <a href="#/stats" className="text-[13px] text-emerald-300 hover:underline">
              详细数据 →
            </a>
          </div>
          <div className="mt-3 flex flex-wrap gap-1.5">
            {form.map((g) => (
              <a key={g.id} href={`#/replay/${g.id}`} title={`${formatDate(g.started_at)} · ${g.rank} 位 · ${g.scores[g.human]} 点`} className="transition hover:-translate-y-0.5">
                <RankBadge rank={g.rank} />
              </a>
            ))}
          </div>
        </Card>
      )}

      <Card className="mt-5 p-0">
        <div className="flex items-center px-5 pt-4 pb-2">
          <span className="text-[14px] font-semibold">最近对局</span>
          <span className="flex-1" />
          <a href="#/logs" className="text-[13px] text-emerald-300 hover:underline">
            全部牌谱 →
          </a>
        </div>
        {games === null ? (
          <div className="px-5 pb-5 text-[14px] text-white/45">读取中…</div>
        ) : games.length === 0 ? (
          <Empty />
        ) : (
          <table className="w-full text-[14px]">
            <tbody>
              {games.slice(0, 6).map((g) => (
                <tr key={g.id} className="border-t border-white/5 transition-colors hover:bg-white/[0.04]">
                  <td className="py-2.5 pl-5">
                    <RankBadge rank={g.rank} />
                  </td>
                  <td className="px-3 py-2.5 num text-[13px] text-white/75">{formatDate(g.started_at)}</td>
                  <td className="px-3 py-2.5">
                    <span className="rounded-md bg-white/[0.07] px-2 py-0.5 text-[12px] text-white/75">{g.length === 'tonpuu' ? '东风' : '半庄'}</span>
                    {g.autoplay === 'full' && <span className="ml-1.5 rounded-md bg-sky-400/10 px-2 py-0.5 text-[12px] text-sky-200/80">代打</span>}
                  </td>
                  <td className="px-3 py-2.5 text-right num">{g.scores[g.human]}</td>
                  <td className={`px-3 py-2.5 text-right num ${g.point >= 0 ? 'text-emerald-300' : 'text-rose-300'}`}>
                    {g.point >= 0 ? '+' : ''}
                    {g.point.toFixed(1)}
                  </td>
                  <td className="px-3 py-2.5 text-right text-[12px] text-white/50 num" title="与 AI 的一致率（已复盘的对局）">
                    {g.review?.rate != null ? `一致 ${(g.review.rate * 100).toFixed(0)}%` : ''}
                  </td>
                  <td className="py-2.5 pr-5 text-right">
                    <a href={`#/replay/${g.id}`} className="inline-flex items-center gap-1 rounded-md bg-white/10 px-3 py-1 text-[13px] hover:bg-white/20">
                      <ScrollText size={14} />
                      回放
                    </a>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
    </Shell>
  )
}

function Headline({ icon: Icon, label, value }: { icon: LucideIcon; label: string; value: string }) {
  return (
    <Card>
      <div className="flex items-center gap-2 text-[13px] text-white/55">
        <Icon size={15} className="text-emerald-300/80" />
        {label}
      </div>
      <div className="mt-1.5 num text-[30px] font-bold">{value}</div>
    </Card>
  )
}

/** No games yet: a quiet picture and what to do next. */
function Empty() {
  return (
    <div className="flex flex-col items-center px-5 pt-4 pb-8 text-center">
      <img src="/logo/hibari-small.svg" alt="" className="h-16 w-auto opacity-60" />
      <div className="mt-3 text-[15px] font-semibold text-white/80">还没有对局记录</div>
      <div className="mt-1 text-[13px] text-white/50">打完的对局会出现在这里，可以回放，也可以让 AI 复盘。</div>
      <div className="mt-3 flex items-center gap-1.5 text-[12px] text-white/40">
        <Crosshair size={13} />
        点上方「开始半庄」打第一局
      </div>
    </div>
  )
}
