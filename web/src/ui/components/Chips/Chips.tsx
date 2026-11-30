import type { ReactNode } from 'react'
import { cx } from '../../nui/cx'
import './chips.css'

export interface ChipOption<T extends string> {
  value: T
  label: ReactNode
}

// Wrapping filter chips for an open-ended list (jobs, tags). Active chip is sand-tinted, not filled.
// Use Segmented when there are 2-5 fixed options.
export function Chips<T extends string>({
  options,
  value,
  onChange,
}: {
  options: ChipOption<T>[]
  value: T
  onChange: (value: T) => void
}) {
  return (
    <div className="chips">
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          className={cx('chip', value === option.value && 'active')}
          onClick={() => onChange(option.value)}
        >
          {option.label}
        </button>
      ))}
    </div>
  )
}
