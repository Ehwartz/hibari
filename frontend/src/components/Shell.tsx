import type { ReactNode } from 'react'
import { ChartColumn, House, type LucideIcon, ScrollText, Settings, Swords, Target, UserRound } from 'lucide-react'
import { assetUrl } from '../lib/api'
import { useAppSettings } from '../lib/appearance'
import { Avatar } from './Avatar'

export const NAV: { href: string; label: string; icon: LucideIcon }[] = [
  { href: '#/', label: '主页', icon: House },
  { href: '#/new', label: '对局', icon: Swords },
  { href: '#/logs', label: '牌谱', icon: ScrollText },
  { href: '#/drill', label: '练习', icon: Target },
  { href: '#/stats', label: '数据', icon: ChartColumn },
  { href: '#/settings', label: '设置', icon: Settings },
  { href: '#/user', label: '用户', icon: UserRound },
]

function isCurrent(href: string) {
  const hash = location.hash.split('?')[0] || '#/'
  return href === '#/' ? hash === '#/' || hash === '#' || hash === '' : hash.startsWith(href)
}

function Sidebar() {
  const settings = useAppSettings()
  const name = settings?.player_name ?? null

  return (
    <aside className="flex w-[210px] shrink-0 flex-col border-r border-white/[0.07] bg-gradient-to-b from-black/55 to-black/40">
      <a href="#/" className="flex items-center gap-3 px-5 pt-6 pb-5">
        <img src="/logo/hibari-small.svg" alt="" className="h-[46px] w-auto shrink-0" />
        <div>
          <div className="flex items-baseline gap-2">
            <span className="text-[24px] leading-tight font-black tracking-[0.15em]">雲雀</span>
            <span className="text-[13px] font-bold tracking-wider text-emerald-300">Hibari</span>
          </div>
          <div className="mt-0.5 text-[12px] tracking-wide text-white/50">AI 麻雀训练场</div>
        </div>
      </a>
      <nav className="flex flex-col gap-1 px-3">
        {NAV.map((n) => {
          const on = isCurrent(n.href)
          const Icon = n.icon
          return (
            <a
              key={n.href}
              href={n.href}
              className={`relative flex items-center gap-3 rounded-lg px-4 py-2.5 text-[15px] tracking-wide transition ${on ? 'bg-emerald-500/[0.13] font-semibold text-white' : 'text-white/60 hover:bg-white/[0.06] hover:text-white'}`}
            >
              {/* the current page: a lit bar on the left edge */}
              {on && <span className="absolute top-2 bottom-2 left-0 w-[3px] rounded-full bg-emerald-400 shadow-[0_0_8px_rgba(52,211,153,.7)]" />}
              <Icon size={18} strokeWidth={on ? 2.2 : 1.8} className={on ? 'text-emerald-300' : 'text-white/45'} />
              {n.label}
            </a>
          )
        })}
      </nav>
      <div className="flex-1" />
      <div className="border-t border-white/10 px-5 py-4 text-[12px] text-white/45">
        {name ? (
          <a href="#/user" className="flex items-center gap-2.5 text-[14px] text-white/85 hover:text-white">
            <Avatar url={assetUrl(settings, 'avatar_player')} name={name} size={36} />
            <span className="truncate">{name}</span>
          </a>
        ) : (
          <span className="text-white/35">后端未连接</span>
        )}
        <a href="#/preview" className="mt-2 block hover:text-white/75">
          界面预览（演示数据）
        </a>
      </div>
    </aside>
  )
}

/** Page frame for the non-table screens: left sidebar + content. */
export function Shell({ title, children, actions }: { title: string; children: ReactNode; actions?: ReactNode }) {
  return (
    <div className="flex h-full bg-black/25 text-white">
      <Sidebar />
      <main className="flex-1 overflow-auto">
        <div className="mx-auto max-w-[1100px] px-8 py-7">
          {/* a page with its own heading (the home page's hero) passes an empty title */}
          {(title || actions) && (
            <div className="mb-5 flex items-center gap-3">
              <h1 className="text-[24px] font-bold tracking-wide">{title}</h1>
              <span className="flex-1" />
              {actions}
            </div>
          )}
          {children}
        </div>
      </main>
    </div>
  )
}

export function Card({ children, className = '' }: { children: ReactNode; className?: string }) {
  // a raised surface: faint top-lit gradient, a hairline border, a soft shadow below.
  // Default padding unless the caller sets its own (two padding classes would fight: the CSS order wins,
  // not the class order, so `p-0` next to `p-5` did nothing).
  const pad = /(^|\s)p[xytrbl]?-/.test(className) ? '' : 'p-5'
  return (
    <div
      className={`rounded-[14px] border border-white/[0.08] bg-gradient-to-b from-white/[0.055] to-white/[0.025] ${pad} shadow-[inset_0_1px_0_rgba(255,255,255,0.05),0_10px_28px_-14px_rgba(0,0,0,0.7)] ${className}`}
    >
      {children}
    </div>
  )
}

export function ErrorBox({ message }: { message: string }) {
  return <div className="rounded-lg bg-rose-900/50 px-4 py-3 text-[14px] text-rose-100">{message}</div>
}

/** Nothing to show yet: the logo, what this place will hold, and where to go. */
export function EmptyState({ title, text, href, action }: { title: string; text: string; href?: string; action?: string }) {
  return (
    <Card className="flex flex-col items-center px-6 py-10 text-center">
      <img src="/logo/hibari-small.svg" alt="" className="h-16 w-auto opacity-60" />
      <div className="mt-3 text-[16px] font-semibold text-white/85">{title}</div>
      <div className="mt-1 max-w-[420px] text-[13px] leading-relaxed text-white/50">{text}</div>
      {href && action && (
        <a href={href} className="btn-primary mt-4 rounded-full px-5 py-1.5 text-[14px]">
          {action}
        </a>
      )}
    </Card>
  )
}
