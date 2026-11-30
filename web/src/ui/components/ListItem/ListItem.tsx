import type { HTMLAttributes, ReactNode } from 'react'
import { cx } from '../../nui/cx'
import { IconCheck, IconChevronRight } from '../../icons'
import '../Inset/inset.css'
import './list-item.css'

// One row in a list (workers, peds, songs, shifts). It is an Inset.
//   leading  - Avatar, Keycap code or icon on the left
//   title    - bold fg name; subtitle - badges / meta under it
//   trailing - right side (plate, time). Leave empty with onClick to get a chevron.
// With onClick it is a button: hover raises the border and nudges the chevron sand.
// `active` = selected (sand tint + check). `dimmed` = offline / unavailable.
export function ListItem({
  leading,
  title,
  subtitle,
  trailing,
  active,
  dimmed,
  compact,
  onClick,
  className,
}: {
  leading?: ReactNode
  title: ReactNode
  subtitle?: ReactNode
  trailing?: ReactNode
  active?: boolean
  dimmed?: boolean
  compact?: boolean
  onClick?: () => void
  className?: string
}) {
  const Tag = onClick ? 'button' : 'div'
  const side = trailing ?? (active ? <IconCheck /> : onClick ? <IconChevronRight className="list-item-arrow" /> : null)

  return (
    <Tag
      type={onClick ? 'button' : undefined}
      className={cx(
        'list-item inset',
        onClick && 'list-item-button',
        active && 'active',
        dimmed && 'dimmed',
        compact && 'compact',
        className,
      )}
      onClick={onClick}
    >
      {leading}
      <div className="list-item-body">
        <span className="list-item-title">{title}</span>
        {subtitle && <div className="list-item-sub">{subtitle}</div>}
      </div>
      {side && <div className="list-item-side">{side}</div>}
    </Tag>
  )
}

// Vertical list with 8px gaps.
export function List({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cx('list', className)} {...props} />
}

// Label row above a group in a list ("ONLINE ........ 3").
export function ListGroup({ label, count, children }: { label: ReactNode; count?: ReactNode; children: ReactNode }) {
  return (
    <div className="list-group">
      <div className="label list-group-head">
        <span>{label}</span>
        {count !== undefined && <span className="num">{count}</span>}
      </div>
      {children}
    </div>
  )
}
